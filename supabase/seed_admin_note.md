# Seeding Your Single Owner Admin (`app_admins`)

`public.app_admins` is locked down by RLS so no client (`anon` or `authenticated`) can read or modify it. Only `service_role` or the Supabase SQL Editor (`postgres`) can add your owner UUID.

## Steps

1. **Create your user account** in your target Startup & Client Scout Supabase project:
   - Go to **Authentication → Users → Add user → Create new user** (or sign up once from the Flutter app).
   - Recommended: turn **off** public sign-ups under **Authentication → Sign In / Providers** once your account exists.
2. **Copy your User UUID** from the **UID** column in **Authentication → Users**.
3. **Insert your UUID into `public.app_admins`** using the Supabase **SQL Editor**:

   ```sql
   insert into public.app_admins (owner_id)
   values ('<YOUR_AUTH_USER_UUID>')
   on conflict (owner_id) do nothing;
   ```

4. **Verify**:

   ```sql
   select owner_id, created_at from public.app_admins;
   ```

5. **Confirm access from the app**:
   - Sign in as that user in Flutter. You should now be able to read `daily_summaries`, `ideas`, `outreach_emails`, and manage your own `device_tokens`.
   - Any other authenticated account (not in `app_admins`) will see 0 rows and be denied all updates.
