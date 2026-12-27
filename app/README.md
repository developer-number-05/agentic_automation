# Morning Inbox App (Flutter)

Placeholder for the **Startup & Client Scout** Flutter mobile application.

## Planned Features
- Morning Inbox feed of overnight summaries and scored startup/client ideas
- Source verification view showing real quotes and original URLs
- Push notification intake via Firebase Cloud Messaging (FCM)
- **1-tap approved outreach**: review draft emails and explicitly trigger the `send-email` Supabase Edge Function (zero auto-sending)

## Client Configuration
The Flutter app will only receive **public client keys** (`SUPABASE_URL`, `SUPABASE_ANON_KEY`) protected by Row-Level Security (RLS). Never place `SUPABASE_SERVICE_ROLE_KEY`, LLM keys, email API keys, or Firebase service account JSON files in this directory.

See [`docs/secrets-checklist.md`](../docs/secrets-checklist.md) for details.
