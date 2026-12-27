// Supabase Edge Function: notify-morning
// Triggered by a Supabase Database Webhook on `public.daily_summaries` INSERT.
// Sends morning push notifications via Firebase Cloud Messaging (FCM HTTP v1)
// using an RS256-signed Service Account JWT (Web Crypto API — no legacy keys).
//
// Security:
//   - Requires POST only (405 otherwise).
//   - Requires header `x-webhook-secret` matching `NOTIFY_WEBHOOK_SECRET`
//     via constant-time comparison (401 on missing/mismatch).
//   - Automatically prunes stale/unregistered FCM tokens from `public.device_tokens`.
//   - Sanitizes all error strings so private keys, JWTs, or OAuth tokens never leak.

import { createClient } from "npm:@supabase/supabase-js@2";

const FCM_SCOPE = "https://www.googleapis.com/auth/firebase.messaging";
const GOOGLE_TOKEN_URL = "https://oauth2.googleapis.com/token";
const ANDROID_CHANNEL_ID = "morning_scout_daily";

interface WebhookPayload {
  type?: unknown;
  table?: unknown;
  record?: Record<string, unknown>;
}

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

function jsonResponse(status: number, payload: Record<string, unknown>): Response {
  return new Response(JSON.stringify(payload), {
    status,
    headers: { "Content-Type": "application/json; charset=utf-8" },
  });
}

function requireEnv(name: string): string {
  const val = (Deno.env.get(name) ?? "").trim();
  if (!val) {
    throw new Error(`Missing required server secret: ${name}`);
  }
  return val;
}

function timingSafeEqualString(a: string, b: string): boolean {
  const encoder = new TextEncoder();
  const aBytes = encoder.encode(a);
  const bBytes = encoder.encode(b);
  const maxLen = Math.max(aBytes.length, bBytes.length);
  let diff = aBytes.length ^ bBytes.length;
  for (let i = 0; i < maxLen; i++) {
    diff |= (aBytes[i] ?? 0) ^ (bBytes[i] ?? 0);
  }
  return diff === 0;
}

function toNonNegativeInt(value: unknown): number {
  const parsed = typeof value === "number" ? value : Number(value);
  if (!Number.isFinite(parsed) || parsed < 0) {
    return 0;
  }
  return Math.floor(parsed);
}

function sanitizeErrorMessage(err: unknown, secretValues: string[]): string {
  let msg = err instanceof Error ? err.message : String(err ?? "Unknown error");
  msg = msg.split("\n")[0].replace(/\s+/g, " ").trim();

  for (const secret of secretValues) {
    if (secret && secret.length >= 6) {
      msg = msg.split(secret).join("[REDACTED]");
    }
  }

  msg = msg
    .replace(/-----BEGIN [A-Z ]+-----.*?-----END [A-Z ]+-----/gs, "[REDACTED_KEY]")
    .replace(/Bearer\s+[A-Za-z0-9._\-]+/gi, "Bearer [REDACTED]")
    .replace(/\bya29\.[A-Za-z0-9._\-]+\b/g, "[REDACTED]")
    .replace(/\beyJ[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\.[A-Za-z0-9_\-]+\b/g, "[REDACTED_JWT]");

  return (msg || "Notification error").slice(0, 300);
}

function bytesToBase64Url(bytes: Uint8Array): string {
  const chunkSize = 0x8000;
  let binary = "";
  for (let i = 0; i < bytes.length; i += chunkSize) {
    binary += String.fromCharCode(...bytes.subarray(i, i + chunkSize));
  }
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function stringToBase64Url(input: string): string {
  return bytesToBase64Url(new TextEncoder().encode(input));
}

function pemToPkcs8Bytes(pem: string): Uint8Array {
  const normalized = pem.replace(/\\n/g, "\n");
  const stripped = normalized
    .replace(/-----BEGIN PRIVATE KEY-----/g, "")
    .replace(/-----END PRIVATE KEY-----/g, "")
    .replace(/\s+/g, "");
  if (!stripped) {
    throw new Error("Invalid service account private_key PEM");
  }
  const binary = atob(stripped);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) {
    bytes[i] = binary.charCodeAt(i);
  }
  return bytes;
}

function parseServiceAccount(rawJson: string): ServiceAccount {
  let parsed: Record<string, unknown>;
  try {
    parsed = JSON.parse(rawJson) as Record<string, unknown>;
  } catch {
    throw new Error("FCM_SERVICE_ACCOUNT_JSON is not valid JSON");
  }
  const projectId = String(parsed.project_id ?? "").trim();
  const clientEmail = String(parsed.client_email ?? "").trim();
  const privateKey = String(parsed.private_key ?? "").trim();

  if (!projectId || !clientEmail || !privateKey) {
    throw new Error(
      "FCM_SERVICE_ACCOUNT_JSON must contain project_id, client_email, and private_key",
    );
  }

  return {
    project_id: projectId,
    client_email: clientEmail,
    private_key: privateKey,
  };
}

async function getFcmAccessToken(
  sa: ServiceAccount,
  secretsUsed: string[],
): Promise<string> {
  const nowSec = Math.floor(Date.now() / 1000);
  const headerB64 = stringToBase64Url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const payloadB64 = stringToBase64Url(
    JSON.stringify({
      iss: sa.client_email,
      scope: FCM_SCOPE,
      aud: GOOGLE_TOKEN_URL,
      iat: nowSec,
      exp: nowSec + 3600,
    }),
  );
  const signingInput = `${headerB64}.${payloadB64}`;

  const keyBytes = pemToPkcs8Bytes(sa.private_key);
  const cryptoKey = await crypto.subtle.importKey(
    "pkcs8",
    keyBytes,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );

  const signatureBuffer = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    cryptoKey,
    new TextEncoder().encode(signingInput),
  );
  const assertion = `${signingInput}.${bytesToBase64Url(new Uint8Array(signatureBuffer))}`;
  secretsUsed.push(assertion);

  const tokenResp = await fetch(GOOGLE_TOKEN_URL, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });

  if (!tokenResp.ok) {
    throw new Error(`FCM OAuth token exchange failed (HTTP ${tokenResp.status})`);
  }

  const tokenData = (await tokenResp.json()) as { access_token?: string };
  const accessToken = tokenData.access_token;
  if (!accessToken) {
    throw new Error("FCM OAuth token response missing access_token");
  }
  secretsUsed.push(accessToken);
  return accessToken;
}

function isStaleTokenError(status: number, bodyText: string): boolean {
  if (status === 404) {
    return true;
  }
  const lower = bodyText.toLowerCase();
  if (
    lower.includes("unregistered") ||
    lower.includes("not a valid fcm registration token") ||
    lower.includes("invalid registration token") ||
    lower.includes("requested entity was not found")
  ) {
    return true;
  }
  try {
    const parsed = JSON.parse(bodyText) as {
      error?: { details?: Array<{ errorCode?: string }> };
    };
    const details = parsed.error?.details ?? [];
    return details.some(
      (d) =>
        d.errorCode === "UNREGISTERED" ||
        d.errorCode === "INVALID_ARGUMENT",
    );
  } catch {
    return false;
  }
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method !== "POST") {
    return jsonResponse(405, { ok: false, error: "Method not allowed" });
  }

  // 1. Validate required server secrets
  let supabaseUrl: string;
  let serviceRoleKey: string;
  let expectedSecret: string;
  try {
    supabaseUrl = requireEnv("SUPABASE_URL");
    serviceRoleKey = requireEnv("SUPABASE_SERVICE_ROLE_KEY");
    expectedSecret = requireEnv("NOTIFY_WEBHOOK_SECRET");
  } catch (err) {
    return jsonResponse(500, {
      ok: false,
      error: sanitizeErrorMessage(err, []),
    });
  }

  const secretsUsed: string[] = [serviceRoleKey, expectedSecret];

  // 2. Constant-time webhook secret check
  const providedSecret = (req.headers.get("x-webhook-secret") ?? "").trim();
  if (!providedSecret || !timingSafeEqualString(providedSecret, expectedSecret)) {
    return jsonResponse(401, { ok: false, error: "Unauthorized: invalid webhook secret" });
  }

  // 3. Parse Supabase Database Webhook payload
  let payload: WebhookPayload;
  try {
    payload = (await req.json()) as WebhookPayload;
  } catch {
    return jsonResponse(400, { ok: false, error: "Invalid JSON payload" });
  }

  if (payload.type !== "INSERT" || payload.table !== "daily_summaries") {
    return jsonResponse(200, {
      ok: true,
      skipped: true,
      message: "Ignored non-INSERT or non-daily_summaries event",
    });
  }

  const record = payload.record;
  if (!record || typeof record !== "object") {
    return jsonResponse(400, { ok: false, error: "Missing webhook record object" });
  }

  const runDate = String(record.run_date ?? "").trim();
  if (!runDate) {
    return jsonResponse(400, { ok: false, error: "Missing record.run_date" });
  }

  const passCount = toNonNegativeInt(record.pass_count);
  const emailsReadyCount = toNonNegativeInt(record.emails_ready_count);
  const risingCount = toNonNegativeInt(record.rising_count);

  const title = `Morning Scout (${runDate})`;
  const bodyParts = [`${passCount} passing ideas · ${emailsReadyCount} emails ready`];
  if (risingCount > 0) {
    bodyParts.push(`${risingCount} rising`);
  }
  const body = bodyParts.join(" · ");
  const dataPayload: Record<string, string> = {
    type: "daily_summary",
    run_date: runDate,
    route: "/summary",
  };

  // 4. Query registered FCM tokens via service_role client
  const adminClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: tokenRows, error: tokenErr } = await adminClient
    .from("device_tokens")
    .select("fcm_token");

  if (tokenErr) {
    return jsonResponse(500, {
      ok: false,
      error: sanitizeErrorMessage(tokenErr.message, secretsUsed),
    });
  }

  const tokens = (tokenRows ?? [])
    .map((r) => String(r.fcm_token ?? "").trim())
    .filter(Boolean);

  if (tokens.length === 0) {
    return jsonResponse(200, {
      ok: true,
      sent: 0,
      pruned: 0,
      message: "no registered devices",
    });
  }

  // 5. Authenticate to FCM HTTP v1 using Service Account RS256 JWT
  let serviceAccount: ServiceAccount;
  let accessToken: string;
  try {
    const rawSa = requireEnv("FCM_SERVICE_ACCOUNT_JSON");
    secretsUsed.push(rawSa);
    serviceAccount = parseServiceAccount(rawSa);
    secretsUsed.push(serviceAccount.private_key);
    accessToken = await getFcmAccessToken(serviceAccount, secretsUsed);
  } catch (err) {
    return jsonResponse(500, {
      ok: false,
      error: sanitizeErrorMessage(err, secretsUsed),
    });
  }

  // 6. Send notifications and prune stale/unregistered tokens
  const endpoint = `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(
    serviceAccount.project_id,
  )}/messages:send`;

  let sent = 0;
  let failed = 0;
  let pruned = 0;

  for (const fcmToken of tokens) {
    try {
      const fcmResp = await fetch(endpoint, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${accessToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          message: {
            token: fcmToken,
            notification: { title, body },
            data: dataPayload,
            android: {
              priority: "HIGH",
              notification: {
                channel_id: ANDROID_CHANNEL_ID,
              },
            },
          },
        }),
      });

      if (fcmResp.ok) {
        sent += 1;
        continue;
      }

      const respText = await fcmResp.text();
      if (isStaleTokenError(fcmResp.status, respText)) {
        const { error: deleteErr } = await adminClient
          .from("device_tokens")
          .delete()
          .eq("fcm_token", fcmToken);
        if (!deleteErr) {
          pruned += 1;
        } else {
          failed += 1;
        }
      } else {
        failed += 1;
      }
    } catch {
      failed += 1;
    }
  }

  return jsonResponse(200, {
    ok: true,
    sent,
    failed,
    pruned,
  });
});
