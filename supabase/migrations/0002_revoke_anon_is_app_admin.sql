-- Ensure `anon` cannot directly execute `public.is_app_admin()` via RPC.
revoke execute on function public.is_app_admin() from anon;
