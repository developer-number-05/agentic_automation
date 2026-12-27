# Morning Scout (Flutter Inbox App)

Dark Material 3 mobile inbox for **Startup & Client Scout** (`package: scout_inbox`).

- **3 tabs only**: `Summary` · `Ideas` · `Emails`
- **Zero bloat**: no bot toggles, no Run Now triggers, no GitHub tokens, no auto-sending
- **Strict key separation**: public client keys only (`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`), protected by Supabase RLS

## Run

Pass your **public** Supabase client config via `--dart-define` (never commit keys):

```bash
cd app
flutter pub get
flutter run \
  --dart-define=SUPABASE_URL=https://yfvcnqcyjtqidrebmcyg.supabase.co \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=<YOUR_SUPABASE_PUBLISHABLE_ANON_KEY>
```

> Do **not** pass `SUPABASE_SERVICE_ROLE_KEY`, LLM API keys, Gmail/Resend secrets, or Firebase service account JSON to Flutter.

## Firebase Push Notifications (Optional until configured)

Firebase initializes inside a `try/catch`, so Login, Summary, Ideas, and Emails work right away without crashing.

When ready to enable morning FCM push notifications:
1. Place `google-services.json` (gitignored) at `app/android/app/google-services.json`.
2. For iOS, place `GoogleService-Info.plist` (gitignored) at `app/ios/Runner/GoogleService-Info.plist`.
3. See [`docs/secrets-checklist.md`](../docs/secrets-checklist.md) for the matching `notify-morning` Edge Function and Database Webhook setup.

## Verify

```bash
cd app
flutter analyze
flutter test
```
