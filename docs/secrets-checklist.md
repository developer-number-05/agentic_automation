# Secrets & Configuration Checklist

This checklist separates **server-side secrets** (never commit to Git, never bundle in Flutter) from **public client keys** (safe in mobile builds when Supabase RLS is properly enforced).

> Mirror only placeholder names in [`.env.example`](../.env.example). Keep real values in local `.env` (gitignored), GitHub Actions Secrets, and Supabase Edge Function Secrets.

---

## 1. Server-Side Secrets (Private — Never Expose to Client)

### GitHub Actions (`.github/workflows/overnight-scout.yml` → `pipeline/`)

**How to add them step-by-step:**
1. Open [Actions secrets and variables](https://github.com/developer-number-05/agentic_automation/settings/secrets/actions).
2. Click **New repository secret**.
3. Paste the exact **Secret Name** below (case-sensitive) and its value, then click **Add secret**.
4. Repeat for each required secret (optional secrets can be skipped — `sheet_sync.py` exits `0` cleanly when `GOOGLE_SHEETS_CREDENTIALS_JSON` is unset).
5. To verify without writing to Supabase, open the **Actions** tab → **Overnight Scout Pipeline** → **Run workflow** with `dry_run: true` and `skip_llm: true`.

| Secret Name | Required? | Purpose | Notes |
| :--- | :--- | :--- | :--- |
| `SUPABASE_URL` | Required (live runs) | Target Supabase project URL (`personal-os`: `https://yfvcnqcyjtqidrebmcyg.supabase.co`) | Do **not** use the `perspective` project URL |
| `SUPABASE_SERVICE_ROLE_KEY` | Required (live runs) | Writes `raw_items`, `ideas`, `outreach_emails`, `daily_summaries` bypassing RLS | **CRITICAL**: server-side only, never in Flutter |
| `LLM_PROVIDER` | Required (LLM runs) | Provider name for `call_llm_json()` | One of: `gemini`, `openai`, `openrouter` |
| `LLM_API_KEY` | Required (LLM runs) | API key for the chosen LLM provider | Never commit or put in `app/` |
| `LLM_MODEL` | Optional | Overrides the default model for `LLM_PROVIDER` | Defaults: `gemini-2.0-flash`, `gpt-4o-mini`, `google/gemini-2.0-flash-001` |
| `GOOGLE_SHEETS_CREDENTIALS_JSON` | Optional | Full Google service account JSON for `sheet_sync.py` | If unset, `sheet_sync.py` skips cleanly with exit `0` |
| `GOOGLE_SHEET_ID` | Optional | Target Google Spreadsheet ID for `sheet_sync.py` | Defaults to `1_60gsphSLs1xOjugBoRYtKpaCNkHPFTFcz-a-o-ouIQ` |

### Supabase Edge Functions (`supabase/functions/`)

Set secrets on project `personal-os` (`yfvcnqcyjtqidrebmcyg`) via the Supabase Dashboard (**Edge Functions → Secrets**) or CLI:

| Secret Name | Used By | Purpose | Notes |
| :--- | :--- | :--- | :--- |
| `SUPABASE_URL` | `send-email`, `notify-morning` | Supabase project URL | Auto-provided by Supabase Edge runtime |
| `SUPABASE_SERVICE_ROLE_KEY` | `send-email`, `notify-morning` | Privileged read/write of drafts, tokens, and send logs | Auto-provided by Supabase Edge runtime; **never** in Flutter |
| `OWNER_USER_ID` | `send-email` | Your single owner `auth.users.id` UUID | Must also exist in `public.app_admins` |
| `EMAIL_PROVIDER` | `send-email` | Active sender backend | `gmail` or `resend` |
| `GMAIL_CLIENT_ID` | `send-email` (`gmail`) | Google OAuth2 client ID | Required when `EMAIL_PROVIDER=gmail` |
| `GMAIL_CLIENT_SECRET` | `send-email` (`gmail`) | Google OAuth2 client secret | Required when `EMAIL_PROVIDER=gmail` |
| `GMAIL_REFRESH_TOKEN` | `send-email` (`gmail`) | Google OAuth2 refresh token (`gmail.send` scope) | Required when `EMAIL_PROVIDER=gmail` |
| `GMAIL_SENDER_EMAIL` | `send-email` (`gmail`) | Verified sender address (e.g., `sjai5803@gmail.com`) | Required when `EMAIL_PROVIDER=gmail` |
| `RESEND_API_KEY` | `send-email` (`resend`) | Resend API key | Required when `EMAIL_PROVIDER=resend` |
| `RESEND_FROM_EMAIL` | `send-email` (`resend`) | Verified Resend sender address | Required when `EMAIL_PROVIDER=resend` |
| `NOTIFY_WEBHOOK_SECRET` | `notify-morning` | Random shared secret checked via constant-time `x-webhook-secret` header | Generate with e.g. `openssl rand -hex 32` |
| `FCM_SERVICE_ACCOUNT_JSON` | `notify-morning` | Full Firebase Service Account JSON (`project_id`, `client_email`, `private_key`) | **CRITICAL**: never commit or put in `app/` |

#### `supabase secrets set` — `send-email` (Gmail example)

```bash
supabase secrets set \
  --project-ref yfvcnqcyjtqidrebmcyg \
  OWNER_USER_ID="<YOUR_AUTH_USER_UUID>" \
  EMAIL_PROVIDER="gmail" \
  GMAIL_CLIENT_ID="<GOOGLE_OAUTH_CLIENT_ID>" \
  GMAIL_CLIENT_SECRET="<GOOGLE_OAUTH_CLIENT_SECRET>" \
  GMAIL_REFRESH_TOKEN="<GOOGLE_OAUTH_REFRESH_TOKEN>" \
  GMAIL_SENDER_EMAIL="sjai5803@gmail.com"
```

#### `supabase secrets set` — `send-email` (Resend alternative)

```bash
supabase secrets set \
  --project-ref yfvcnqcyjtqidrebmcyg \
  OWNER_USER_ID="<YOUR_AUTH_USER_UUID>" \
  EMAIL_PROVIDER="resend" \
  RESEND_API_KEY="<RESEND_API_KEY>" \
  RESEND_FROM_EMAIL="you@yourdomain.com"
```

#### Firebase Setup (Free Spark Plan) for `notify-morning`

1. Go to [Firebase Console](https://console.firebase.google.com/) and create a free project (e.g., `scout-inbox-notify`).
2. **Register mobile apps** under **Project Settings → General**:
   - **Android**: add package name (e.g., `com.scout.morning_inbox`), download `google-services.json`, place locally at `app/android/app/google-services.json` (**gitignored**).
   - **iOS**: add bundle ID, download `GoogleService-Info.plist`, place locally at `app/ios/Runner/GoogleService-Info.plist` (**gitignored**).
3. **Generate a Service Account JSON** (for FCM HTTP v1 — **never** use deprecated legacy server keys):
   - Open **Project Settings → Service accounts → Generate new private key**.
   - Store the downloaded JSON **outside** the repository (or match `*service_account*.json` in `.gitignore`).
4. Verify **Cloud Messaging API (V1)** is enabled under **Project Settings → Cloud Messaging**.

#### `supabase secrets set` — `notify-morning`

```bash
supabase secrets set \
  --project-ref yfvcnqcyjtqidrebmcyg \
  NOTIFY_WEBHOOK_SECRET="<LONG_RANDOM_HEX_SECRET>" \
  FCM_SERVICE_ACCOUNT_JSON='{"type":"service_account","project_id":"...","client_email":"...","private_key":"-----BEGIN PRIVATE KEY-----\\n...\\n-----END PRIVATE KEY-----\\n"}'
```

#### Deploy Commands (run only when ready)

```bash
# 1. send-email (JWT verification ON — requires owner Supabase Auth session)
supabase functions deploy send-email --project-ref yfvcnqcyjtqidrebmcyg

# 2. notify-morning (--no-verify-jwt because Supabase DB Webhooks don't send a user JWT;
#    protected instead by constant-time `x-webhook-secret` verification inside the function)
supabase functions deploy notify-morning --no-verify-jwt --project-ref yfvcnqcyjtqidrebmcyg
```

#### Supabase Database Webhook Config (`notify-morning`)

1. Open **Supabase Dashboard → Database → Webhooks → Create a new hook**.
2. **Name**: `notify_morning_on_summary_insert`
3. **Table**: `public.daily_summaries`
4. **Events**: check **`INSERT`** only
5. **Type**: `Supabase Edge Functions` (or HTTP `POST` to `https://yfvcnqcyjtqidrebmcyg.supabase.co/functions/v1/notify-morning`)
6. **HTTP Headers**:
   - `Content-Type`: `application/json`
   - `x-webhook-secret`: `<same value as NOTIFY_WEBHOOK_SECRET>`

#### Smoke Test (`curl`, placeholder secret)

```bash
curl -X POST "https://yfvcnqcyjtqidrebmcyg.supabase.co/functions/v1/notify-morning" \
  -H "Content-Type: application/json" \
  -H "x-webhook-secret: <YOUR_NOTIFY_WEBHOOK_SECRET>" \
  -d '{
    "type": "INSERT",
    "table": "daily_summaries",
    "record": {
      "run_date": "2026-12-28",
      "pass_count": 2,
      "emails_ready_count": 3,
      "rising_count": 1
    }
  }'
```

Expected response when no device tokens exist yet:
`{"ok":true,"sent":0,"pruned":0,"message":"no registered devices"}`

### Local Development Only
| Variable Name | Purpose | Notes |
| :--- | :--- | :--- |
| `HUNTER_USER_AGENT` | Optional polite `User-Agent` header for HTTP fetches | Defaults to `StartupClientScout/0.1 (polite public research fetcher)` |
| `LOG_LEVEL` | Pipeline logging verbosity (`INFO`, `DEBUG`) | Defaults to `INFO` |

---

## 2. Public Client Keys (Safe for Flutter with RLS Enabled)

Pass to Flutter via `--dart-define` / `--dart-define-from-file` (do **not** commit populated env files):

| Key Name | Platform | Purpose | Safety Requirement |
| :--- | :--- | :--- | :--- |
| `SUPABASE_URL` | Android / iOS | Connects app to Supabase Auth, DB, and Edge Functions | Public endpoint |
| `SUPABASE_ANON_KEY` | Android / iOS | Public anon/publishable client key | **Must** be protected by strict Postgres RLS policies on every table |
| `google-services.json` | Android (`app/android/app/`) | Firebase client config for FCM | Gitignored in this repo; keep local / inject in CI |
| `GoogleService-Info.plist` | iOS (`app/ios/Runner/`) | Firebase client config for FCM | Gitignored in this repo; keep local / inject in CI |

---

## Pre-Flight Security Checks
- [ ] `.env`, service account JSON keys, `google-services.json`, and `GoogleService-Info.plist` are ignored by `.gitignore`.
- [ ] No real secret appears in `.env.example`, `.github/workflows/`, `app/`, `docs/`, or commit history.
- [ ] RLS is enabled on all Supabase tables before deploying the Flutter app.
- [ ] `send-email` verifies both caller auth (`OWNER_USER_ID` + `app_admins`) and atomic `ready -> sending` lock before sending.
- [ ] `notify-morning` enforces constant-time `x-webhook-secret` verification.
- [ ] Rotate any key immediately if accidentally logged or committed.
