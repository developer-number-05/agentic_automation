# Startup & Client Scout

An overnight, laptop-off research and outreach scout powered by **GitHub Actions (Python 3.12)**, **Supabase (Postgres + RLS + Edge Functions)**, and a **Flutter Morning Inbox** mobile app for summaries, ideas, push notifications, and **1-tap approved outreach email sending**.

## Folder Guide

| Path | Description |
| :--- | :--- |
| `.github/workflows/` | GitHub Actions workflows for the overnight `Hunter → Judge → Planner` cron |
| `app/` | Flutter Morning Inbox mobile app (placeholder; scaffolded in a later step) |
| `pipeline/` | Python 3.12 scout scripts (`hunter.py`, `judge.py`, `planner.py`, `sheet_sync.py`, `common.py`, `requirements.txt`, `tests/`) |
| `supabase/migrations/` | SQL schema and Row-Level Security (RLS) migrations |
| `supabase/functions/send-email/` | Edge Function for 1-tap approved outreach email sending |
| `supabase/functions/notify-morning/` | Edge Function for FCM morning push notifications |
| `docs/architecture.md` | System flow diagram and IST/UTC schedule |
| `docs/secrets-checklist.md` | Server-side secrets vs. public client keys across GitHub Actions, Supabase, and Flutter |
| `.env.example` | Placeholder environment variable names only (zero real secrets) |

## Schedule

- **Overnight Pipeline (`Hunter → Judge → Planner`)**: **00:30 IST / 19:00 UTC daily** (`0 19 * * *` in GitHub Actions)
- **Morning Push (`notify-morning`)**: Morning IST summary push (exact schedule TBD)
- **Outreach Email (`send-email`)**: **Manual 1-tap only** from the Flutter app

See [`docs/architecture.md`](docs/architecture.md) for the full diagram and schedule table.

## Strict Safety Rules

1. **Real quotes and URLs only** — Never fabricate leads, quotes, contacts, metrics, or source URLs. Every surfaced item must trace back to a real quote and URL.
2. **No auto-sending emails** — The overnight pipeline only creates drafts. Outreach emails are sent strictly one at a time after explicit 1-tap approval inside the app.
3. **Never bypass `403`, `429`, or CAPTCHA** — Respect rate limits and access controls. On HTTP `403`, `429`, or anti-bot/CAPTCHA challenges, log the failure and skip the source.
4. **Keep secrets off the client** — Only public client keys (`SUPABASE_URL`, `SUPABASE_ANON_KEY` with RLS) go into Flutter. All service role keys, LLM keys, email API keys, and service account JSON files stay server-side.
