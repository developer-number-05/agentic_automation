// Supabase Edge Function: send-email
// Sends ONE explicitly approved outreach email from `public.outreach_emails`.
//
// Security & idempotency:
//   - Requires a valid Supabase Auth JWT (`Authorization: Bearer <token>`).
//   - Requires BOTH `user.id === OWNER_USER_ID` AND a row in `public.app_admins`.
//   - NEVER accepts a client-supplied `to_email` (always reads recipient from DB).
//   - Atomically locks `status = 'ready'` -> `status = 'sending'` to prevent double-sends.
//   - Supports `EMAIL_PROVIDER=gmail` (OAuth2 refresh token) or `EMAIL_PROVIDER=resend`.
//   - Sanitizes all persisted/returned error messages so secrets never leak.

import { createClient } from "npm:@supabase/supabase-js@2";

const CORS_HEADERS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const EMAIL_RE = /^[a-zA-Z0-9._%+\-]+@[a-zA-Z0-9.\-]+\.[a-zA-Z]{2,24}$/;
const HEADER_CONTROL_RE = /[\r\n\x00]/;

const MAX_SUBJECT_LEN = 200;
const MAX_BODY_LEN = 20_000;
const MAX_ERROR_LEN = 500;

interface SendEmailRequest {
  email_id?: unknown;
  subject?: unknown;
  body?: unknown;
}

interface ProviderResult {
  provider: "gmail" | "resend";
  provider_id: string | null;
}

function jsonResponse(status: number, payload: Record<string, unknown>): Response {
  return new Response(JSON.stringify(payload), {
    status,
    headers: {
      ...CORS_HEADERS,
      "Content-Type": "application/json; charset=utf-8",
    },
  });
}

function requireEnv(name: string): string {
  const val = (Deno.env.get(name) ?? "").trim();
  if (!val) {
    throw new Error(`Missing required server secret: ${name}`);
  }
  return val;
}

function sanitizeErrorMessage(err: unknown, secretValues: string[]): string {
  let msg = err instanceof Error ? err.message : String(err ?? "Unknown error");
  // Drop multiline stack traces and normalize whitespace.
  msg = msg.split("\n")[0].replace(/\s+/g, " ").trim();

  for (const secret of secretValues) {
    if (secret && secret.length >= 6) {
      msg = msg.split(secret).join("[REDACTED]");
    }
  }

  // Scrub common bearer / API key / OAuth token shapes.
  msg = msg
    .replace(/Bearer\s+[A-Za-z0-9._\-]+/gi, "Bearer [REDACTED]")
    .replace(/\bre_[A-Za-z0-9_]{8,}\b/g, "[REDACTED]")
    .replace(/\bya29\.[A-Za-z0-9._\-]+\b/g, "[REDACTED]")
    .replace(/\b1\/\/[A-Za-z0-9._\-]+\b/g, "[REDACTED]")
    .replace(/\bAIza[A-Za-z0-9_\-]{12,}\b/g, "[REDACTED]");

  if (!msg) {
    msg = "Email provider request failed";
  }
  return msg.slice(0, MAX_ERROR_LEN);
}

function bytesToBase64(bytes: Uint8Array): string {
  const chunkSize = 0x8000;
  let binary = "";
  for (let i = 0; i < bytes.length; i += chunkSize) {
    const chunk = bytes.subarray(i, i + chunkSize);
    binary += String.fromCharCode(...chunk);
  }
  return btoa(binary);
}

function toBase64Url(input: string): string {
  const bytes = new TextEncoder().encode(input);
  return bytesToBase64(bytes).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function encodeMimeHeader(value: string): string {
  // Use RFC 2047 UTF-8 Base64 encoded-word only when non-ASCII chars are present.
  if (/^[\x20-\x7e]*$/.test(value)) {
    return value;
  }
  const encoded = bytesToBase64(new TextEncoder().encode(value));
  return `=?UTF-8?B?${encoded}?=`;
}

function buildRfc2822RawMessage(
  fromEmail: string,
  toEmail: string,
  subject: string,
  bodyText: string,
): string {
  const bodyBase64 = bytesToBase64(new TextEncoder().encode(bodyText)).replace(
    /.{1,76}/g,
    "$&\r\n",
  );
  const headers = [
    `From: ${fromEmail}`,
    `To: ${toEmail}`,
    `Subject: ${encodeMimeHeader(subject)}`,
    "MIME-Version: 1.0",
    'Content-Type: text/plain; charset="UTF-8"',
    "Content-Transfer-Encoding: base64",
  ];
  return `${headers.join("\r\n")}\r\n\r\n${bodyBase64}`;
}

async function sendViaGmail(
  toEmail: string,
  subject: string,
  bodyText: string,
  secretsUsed: string[],
): Promise<ProviderResult> {
  const clientId = requireEnv("GMAIL_CLIENT_ID");
  const clientSecret = requireEnv("GMAIL_CLIENT_SECRET");
  const refreshToken = requireEnv("GMAIL_REFRESH_TOKEN");
  const senderEmail = requireEnv("GMAIL_SENDER_EMAIL");
  secretsUsed.push(clientSecret, refreshToken);

  if (HEADER_CONTROL_RE.test(senderEmail) || !EMAIL_RE.test(senderEmail)) {
    throw new Error("Invalid GMAIL_SENDER_EMAIL configuration");
  }

  const tokenResp = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      client_id: clientId,
      client_secret: clientSecret,
      refresh_token: refreshToken,
      grant_type: "refresh_token",
    }),
  });

  if (!tokenResp.ok) {
    throw new Error(`Gmail OAuth token exchange failed (HTTP ${tokenResp.status})`);
  }

  const tokenData = (await tokenResp.json()) as { access_token?: string };
  const accessToken = tokenData.access_token;
  if (!accessToken) {
    throw new Error("Gmail OAuth token response missing access_token");
  }
  secretsUsed.push(accessToken);

  const rawMime = buildRfc2822RawMessage(senderEmail, toEmail, subject, bodyText);
  const sendResp = await fetch("https://gmail.googleapis.com/gmail/v1/users/me/messages/send", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${accessToken}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({ raw: toBase64Url(rawMime) }),
  });

  if (!sendResp.ok) {
    throw new Error(`Gmail API send failed (HTTP ${sendResp.status})`);
  }

  const sendData = (await sendResp.json()) as { id?: string };
  return {
    provider: "gmail",
    provider_id: sendData.id ?? null,
  };
}

async function sendViaResend(
  toEmail: string,
  subject: string,
  bodyText: string,
  secretsUsed: string[],
): Promise<ProviderResult> {
  const apiKey = requireEnv("RESEND_API_KEY");
  const fromEmail = requireEnv("RESEND_FROM_EMAIL");
  secretsUsed.push(apiKey);

  if (HEADER_CONTROL_RE.test(fromEmail)) {
    throw new Error("Invalid RESEND_FROM_EMAIL configuration");
  }

  const sendResp = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: {
      Authorization: `Bearer ${apiKey}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      from: fromEmail,
      to: [toEmail],
      subject,
      text: bodyText,
    }),
  });

  if (!sendResp.ok) {
    throw new Error(`Resend API send failed (HTTP ${sendResp.status})`);
  }

  const sendData = (await sendResp.json()) as { id?: string };
  return {
    provider: "resend",
    provider_id: sendData.id ?? null,
  };
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }
  if (req.method !== "POST") {
    return jsonResponse(405, { ok: false, error: "Method not allowed" });
  }

  // 1. Validate server runtime configuration
  let supabaseUrl: string;
  let serviceRoleKey: string;
  let ownerUserId: string;
  try {
    supabaseUrl = requireEnv("SUPABASE_URL");
    serviceRoleKey = requireEnv("SUPABASE_SERVICE_ROLE_KEY");
    ownerUserId = requireEnv("OWNER_USER_ID");
  } catch (err) {
    return jsonResponse(500, {
      ok: false,
      error: sanitizeErrorMessage(err, []),
    });
  }

  const secretsUsed: string[] = [serviceRoleKey];

  // 2. Verify Supabase Auth JWT
  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.toLowerCase().startsWith("bearer ")) {
    return jsonResponse(401, { ok: false, error: "Missing Bearer authorization token" });
  }
  const jwt = authHeader.slice(7).trim();
  if (!jwt) {
    return jsonResponse(401, { ok: false, error: "Empty authorization token" });
  }

  const adminClient = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: userData, error: userError } = await adminClient.auth.getUser(jwt);
  if (userError || !userData?.user) {
    return jsonResponse(401, { ok: false, error: "Invalid or expired authorization token" });
  }

  const user = userData.user;

  // 3. Enforce single-owner authorization: OWNER_USER_ID match AND app_admins membership
  if (user.id !== ownerUserId) {
    return jsonResponse(403, { ok: false, error: "Forbidden: caller is not the configured owner" });
  }

  const { data: adminRow, error: adminErr } = await adminClient
    .from("app_admins")
    .select("owner_id")
    .eq("owner_id", user.id)
    .maybeSingle();

  if (adminErr || !adminRow) {
    return jsonResponse(403, { ok: false, error: "Forbidden: caller is not in app_admins" });
  }

  // 4. Parse and validate request JSON (NEVER read `to_email` from client!)
  let payload: SendEmailRequest;
  try {
    payload = (await req.json()) as SendEmailRequest;
  } catch {
    return jsonResponse(400, { ok: false, error: "Invalid JSON request body" });
  }

  const emailId = typeof payload.email_id === "string" ? payload.email_id.trim() : "";
  if (!UUID_RE.test(emailId)) {
    return jsonResponse(400, { ok: false, error: "Invalid or missing email_id UUID" });
  }

  let overrideSubject: string | undefined;
  if (payload.subject !== undefined) {
    if (typeof payload.subject !== "string") {
      return jsonResponse(400, { ok: false, error: "subject must be a string" });
    }
    if (HEADER_CONTROL_RE.test(payload.subject)) {
      return jsonResponse(400, {
        ok: false,
        error: "subject must not contain CR, LF, or NUL characters",
      });
    }
    const trimmed = payload.subject.trim();
    if (!trimmed || trimmed.length > MAX_SUBJECT_LEN) {
      return jsonResponse(400, {
        ok: false,
        error: `subject must be between 1 and ${MAX_SUBJECT_LEN} characters`,
      });
    }
    overrideSubject = trimmed;
  }

  let overrideBody: string | undefined;
  if (payload.body !== undefined) {
    if (typeof payload.body !== "string") {
      return jsonResponse(400, { ok: false, error: "body must be a string" });
    }
    const trimmed = payload.body.trim();
    if (!trimmed || trimmed.length > MAX_BODY_LEN) {
      return jsonResponse(400, {
        ok: false,
        error: `body must be between 1 and ${MAX_BODY_LEN} characters`,
      });
    }
    overrideBody = trimmed;
  }

  // 5. Atomic single-send lock: only `status = 'ready'` -> `status = 'sending'`
  const { data: lockedRow, error: lockErr } = await adminClient
    .from("outreach_emails")
    .update({ status: "sending", error_message: null })
    .eq("id", emailId)
    .eq("status", "ready")
    .select("id, to_email, subject, body, status")
    .maybeSingle();

  if (lockErr) {
    return jsonResponse(500, {
      ok: false,
      error: sanitizeErrorMessage(lockErr.message, secretsUsed),
    });
  }

  if (!lockedRow) {
    return jsonResponse(409, {
      ok: false,
      error: "Email already sent, sending, or skipped",
    });
  }

  // 6. Use DB recipient strictly, apply validated subject/body overrides
  const dbToEmail = String(lockedRow.to_email ?? "").trim();
  const finalSubject = overrideSubject ?? String(lockedRow.subject ?? "").trim();
  const finalBody = overrideBody ?? String(lockedRow.body ?? "").trim();

  if (HEADER_CONTROL_RE.test(dbToEmail) || !EMAIL_RE.test(dbToEmail)) {
    const errMsg = "Invalid recipient email stored in database";
    await adminClient
      .from("outreach_emails")
      .update({ status: "failed", error_message: errMsg })
      .eq("id", emailId);
    return jsonResponse(502, { ok: false, error: errMsg });
  }

  if (
    !finalSubject ||
    finalSubject.length > MAX_SUBJECT_LEN ||
    HEADER_CONTROL_RE.test(finalSubject)
  ) {
    const errMsg = "Invalid subject content";
    await adminClient
      .from("outreach_emails")
      .update({ status: "failed", error_message: errMsg })
      .eq("id", emailId);
    return jsonResponse(502, { ok: false, error: errMsg });
  }

  if (!finalBody || finalBody.length > MAX_BODY_LEN) {
    const errMsg = "Invalid body content";
    await adminClient
      .from("outreach_emails")
      .update({ status: "failed", error_message: errMsg })
      .eq("id", emailId);
    return jsonResponse(502, { ok: false, error: errMsg });
  }

  // 7. Send via configured provider (`gmail` or `resend`)
  const providerName = (Deno.env.get("EMAIL_PROVIDER") ?? "").trim().toLowerCase();
  try {
    let result: ProviderResult;
    if (providerName === "gmail") {
      result = await sendViaGmail(dbToEmail, finalSubject, finalBody, secretsUsed);
    } else if (providerName === "resend") {
      result = await sendViaResend(dbToEmail, finalSubject, finalBody, secretsUsed);
    } else {
      throw new Error("Invalid EMAIL_PROVIDER secret: expected 'gmail' or 'resend'");
    }

    const { error: finalizeErr } = await adminClient
      .from("outreach_emails")
      .update({
        status: "sent",
        sent_at: new Date().toISOString(),
        subject: finalSubject,
        body: finalBody,
        error_message: null,
      })
      .eq("id", emailId);

    if (finalizeErr) {
      return jsonResponse(500, {
        ok: false,
        error: `Email sent via ${result.provider}, but DB update failed: ${sanitizeErrorMessage(
          finalizeErr.message,
          secretsUsed,
        )}`,
      });
    }

    return jsonResponse(200, {
      ok: true,
      provider: result.provider,
      provider_id: result.provider_id,
    });
  } catch (err) {
    const safeError = sanitizeErrorMessage(err, secretsUsed);
    await adminClient
      .from("outreach_emails")
      .update({
        status: "failed",
        error_message: safeError,
      })
      .eq("id", emailId);

    return jsonResponse(502, {
      ok: false,
      error: safeError,
    });
  }
});
