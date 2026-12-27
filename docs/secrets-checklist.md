# Secrets & Configuration Checklist

This checklist separates **server-side secrets** (never commit to Git, never bundle in Flutter) from **public client keys** (safe in mobile builds when Supabase RLS is properly enforced).

> Mirror only placeholder names in [`.env.example`](../.env.example). Keep real values in local `.env` (gitignored), GitHub Actions Secrets, and Supabase Edge Function Secrets.

---

## 1. Server-Side Secrets (Private — Never Expose to Client)

### GitHub Actions (`.github/workflows/` → `pipeline/`)
Set under **GitHub Repo → Settings → Secrets and variables → Actions**:

| Secret Name | Purpose | Notes |
| :--- | :--- | :--- |
| `SUPABASE_URL` | Target Supabase project URL | Shared config value; safe as secret or repo variable |
| `SUPABASE_SERVICE_ROLE_KEY` | Writes overnight runs, signals, and drafts bypassing RLS | **CRITICAL**: server-side only |
| `LLM_API_KEY` | LLM provider API key for `judge.py` and `planner.py` | e.g., Gemini, OpenAI, or Anthropic key |
| `GOOGLE_SHEET_ID` | Target spreadsheet ID for `sheet_sync.py` | Optional if Sheet sync is disabled |
| `GOOGLE_SERVICE_ACCOUNT_JSON` | Full JSON credentials for Google Sheets API | Optional; **never** commit the `.json` key file |
| `HUNTER_USER_AGENT` | Polite identifying `User-Agent` string for HTTP fetches | Optional (e.g., `StartupClientScout/0.1 (+contact@example.com)`) |

### Supabase Edge Functions (`supabase/functions/`)
Set via **Supabase Dashboard → Edge Functions → Secrets** or `supabase secrets set`:

| Secret Name | Used By | Purpose | Notes |
| :--- | :--- | :--- | :--- |
| `SUPABASE_URL` | `send-email`, `notify-morning` | Supabase project URL | Usually auto-injected by Supabase runtime |
| `SUPABASE_SERVICE_ROLE_KEY` | `send-email`, `notify-morning` | Privileged read/write of drafts, tokens, and send logs | **CRITICAL**: server-side only |
| `EMAIL_API_KEY` | `send-email` | Transactional email API key (e.g., Resend) | Server-side only; zero client access |
| `EMAIL_FROM_ADDRESS` | `send-email` | Verified sender address (e.g., `you@yourdomain.com`) | Must match verified domain in provider |
| `EMAIL_REPLY_TO` | `send-email` | Optional Reply-To email address | Optional |
| `FCM_PROJECT_ID` | `notify-morning` | Firebase project ID for FCM HTTP v1 API | Matches Firebase console project |
| `FCM_SERVICE_ACCOUNT_JSON` | `notify-morning` | Firebase Admin / Messaging service account JSON | **CRITICAL**: never commit or put in `app/` |
| `CRON_SHARED_SECRET` | `notify-morning` | Shared secret header to verify scheduled invocations | Generate a long random string |

### Local Development Only
| Variable Name | Purpose | Notes |
| :--- | :--- | :--- |
| `GOOGLE_APPLICATION_CREDENTIALS` | Path to local Google service account JSON file | Keep outside the repo or ensure it matches `.gitignore` |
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
- [ ] No real secret appears in `.env.example`, `app/`, `docs/`, or commit history.
- [ ] RLS is enabled on all Supabase tables before deploying the Flutter app.
- [ ] `send-email` verifies both caller auth and explicit approval state before sending.
- [ ] Rotate any key immediately if accidentally logged or committed.
