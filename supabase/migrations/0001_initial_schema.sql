-- Startup & Client Scout — Initial Schema & Row-Level Security (RLS)
-- Migration: 0001_initial_schema.sql
--
-- Tables (5 app tables + 1 admin allowlist table):
--   1. public.raw_items
--   2. public.daily_summaries
--   3. public.ideas
--   4. public.outreach_emails
--   5. public.device_tokens
--   6. public.app_admins
--
-- Security posture:
--   - RLS is enabled on ALL 6 tables.
--   - `raw_items` and `app_admins` are server-side only (`service_role`).
--   - `daily_summaries`, `ideas`, `outreach_emails`, and `device_tokens`
--     are accessible only to authenticated users listed in `public.app_admins`.
--   - Clients can NEVER mark an outreach email `sent` or alter `to_email`,
--     quotes, scores, or source URLs.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------------
-- 1. raw_items (service_role only)
-- ---------------------------------------------------------------------------
create table if not exists public.raw_items (
  id uuid primary key default gen_random_uuid(),
  fetched_at timestamptz not null default now(),
  source text not null,
  item_type text check (item_type in ('story', 'comment', 'hiring')),
  title text,
  author text,
  source_url text unique not null,
  posted_at timestamptz,
  engagement_json jsonb not null default '{}'::jsonb,
  verbatim_text text not null,
  status text not null default 'new' check (status in ('new', 'processed', 'ignored')),
  run_id uuid
);

create index if not exists idx_raw_items_status on public.raw_items (status);
create index if not exists idx_raw_items_run_id on public.raw_items (run_id);

-- ---------------------------------------------------------------------------
-- 2. daily_summaries (admin SELECT only)
-- ---------------------------------------------------------------------------
create table if not exists public.daily_summaries (
  id uuid primary key default gen_random_uuid(),
  run_date date unique not null,
  pass_count int not null default 0,
  hold_count int not null default 0,
  killed_count int not null default 0,
  rising_count int not null default 0,
  emails_ready_count int not null default 0,
  best_quote text,
  best_quote_url text,
  blocked_sources text[] not null default '{}',
  summary_text text,
  sheet_url text default 'https://docs.google.com/spreadsheets/d/1_60gsphSLs1xOjugBoRYtKpaCNkHPFTFcz-a-o-ouIQ/edit?usp=drivesdk',
  created_at timestamptz not null default now()
);

-- Note: run_date already has a UNIQUE index; source URLs are not stored per row here.

-- ---------------------------------------------------------------------------
-- 3. ideas (admin SELECT; UPDATE only user_status)
-- ---------------------------------------------------------------------------
create table if not exists public.ideas (
  id uuid primary key default gen_random_uuid(),
  run_date date not null,
  problem_key text not null,
  status text not null check (status in ('pass', 'hold', 'killed', 'rising')),
  name text not null,
  pitch text,
  target_buyer text,
  quotes_json jsonb not null default '[]'::jsonb,
  competitors_json jsonb not null default '[]'::jsonb,
  gap text,
  score int check (score between 0 and 25),
  score_breakdown jsonb not null default '{}'::jsonb,
  price_idea text,
  core_feature text,
  skip_list text,
  tech_stack text,
  plan_14_day text,
  first_10_customers text,
  outreach_template text,
  biggest_risk text,
  how_it_dies text,
  cheapest_test text,
  primary_source_url text unique not null,
  user_status text not null default 'new' check (user_status in ('new', 'saved', 'building', 'skipped')),
  created_at timestamptz not null default now()
);

create index if not exists idx_ideas_run_date on public.ideas (run_date desc);
create index if not exists idx_ideas_status on public.ideas (status);
create index if not exists idx_ideas_problem_key on public.ideas (problem_key);

-- ---------------------------------------------------------------------------
-- 4. outreach_emails (admin SELECT; UPDATE subject/body/skip only while ready)
-- ---------------------------------------------------------------------------
create table if not exists public.outreach_emails (
  id uuid primary key default gen_random_uuid(),
  run_date date not null,
  lead_name text not null,
  to_email text not null,
  market text,
  source_url text unique not null,
  source_quote text,
  budget_signal text,
  subject text not null,
  body text not null,
  status text not null default 'ready' check (status in ('ready', 'sending', 'sent', 'skipped', 'failed')),
  error_message text,
  sent_at timestamptz,
  created_at timestamptz not null default now()
);

create index if not exists idx_outreach_emails_run_date on public.outreach_emails (run_date desc);
create index if not exists idx_outreach_emails_status on public.outreach_emails (status);

-- Note: source_url on raw_items & outreach_emails (and primary_source_url on ideas)
-- are already backed by UNIQUE btree indexes.

-- ---------------------------------------------------------------------------
-- 5. device_tokens (admin owner CRUD only)
-- ---------------------------------------------------------------------------
create table if not exists public.device_tokens (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references auth.users (id) on delete cascade,
  fcm_token text unique not null,
  platform text,
  updated_at timestamptz not null default now()
);

create index if not exists idx_device_tokens_owner_id on public.device_tokens (owner_id);

-- ---------------------------------------------------------------------------
-- 6. app_admins (service_role only)
-- ---------------------------------------------------------------------------
create table if not exists public.app_admins (
  owner_id uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Helper: admin check (SECURITY DEFINER so RLS policies can read app_admins
-- without exposing app_admins directly to anon/authenticated roles)
-- ---------------------------------------------------------------------------
create or replace function public.is_app_admin()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select exists (
    select 1
    from public.app_admins
    where owner_id = auth.uid()
  );
$$;

revoke all on function public.is_app_admin() from public, anon;
grant execute on function public.is_app_admin() to authenticated;

-- ---------------------------------------------------------------------------
-- Triggers: defense-in-depth column & state guards
-- ---------------------------------------------------------------------------
create or replace function public.set_device_tokens_updated_at()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_device_tokens_updated_at on public.device_tokens;
create trigger trg_device_tokens_updated_at
  before update on public.device_tokens
  for each row
  execute function public.set_device_tokens_updated_at();

create or replace function public.guard_ideas_client_update()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if current_user in ('authenticated', 'anon') then
    if new.id is distinct from old.id
      or new.run_date is distinct from old.run_date
      or new.problem_key is distinct from old.problem_key
      or new.status is distinct from old.status
      or new.name is distinct from old.name
      or new.pitch is distinct from old.pitch
      or new.target_buyer is distinct from old.target_buyer
      or new.quotes_json is distinct from old.quotes_json
      or new.competitors_json is distinct from old.competitors_json
      or new.gap is distinct from old.gap
      or new.score is distinct from old.score
      or new.score_breakdown is distinct from old.score_breakdown
      or new.price_idea is distinct from old.price_idea
      or new.core_feature is distinct from old.core_feature
      or new.skip_list is distinct from old.skip_list
      or new.tech_stack is distinct from old.tech_stack
      or new.plan_14_day is distinct from old.plan_14_day
      or new.first_10_customers is distinct from old.first_10_customers
      or new.outreach_template is distinct from old.outreach_template
      or new.biggest_risk is distinct from old.biggest_risk
      or new.how_it_dies is distinct from old.how_it_dies
      or new.cheapest_test is distinct from old.cheapest_test
      or new.primary_source_url is distinct from old.primary_source_url
      or new.created_at is distinct from old.created_at
    then
      raise exception 'Clients may only update ideas.user_status';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_guard_ideas_client_update on public.ideas;
create trigger trg_guard_ideas_client_update
  before update on public.ideas
  for each row
  execute function public.guard_ideas_client_update();

create or replace function public.guard_outreach_emails_client_update()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if current_user in ('authenticated', 'anon') then
    if old.status <> 'ready' then
      raise exception 'Only emails with status=ready can be edited or skipped by clients';
    end if;

    if new.status not in ('ready', 'skipped') then
      raise exception 'Clients may only keep status=ready or set status=skipped';
    end if;

    if new.id is distinct from old.id
      or new.run_date is distinct from old.run_date
      or new.lead_name is distinct from old.lead_name
      or new.to_email is distinct from old.to_email
      or new.market is distinct from old.market
      or new.source_url is distinct from old.source_url
      or new.source_quote is distinct from old.source_quote
      or new.budget_signal is distinct from old.budget_signal
      or new.error_message is distinct from old.error_message
      or new.sent_at is distinct from old.sent_at
      or new.created_at is distinct from old.created_at
    then
      raise exception 'Clients may only update subject, body, or skip status on outreach_emails';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_guard_outreach_emails_client_update on public.outreach_emails;
create trigger trg_guard_outreach_emails_client_update
  before update on public.outreach_emails
  for each row
  execute function public.guard_outreach_emails_client_update();

-- ---------------------------------------------------------------------------
-- Enable Row Level Security (RLS) on ALL 6 tables
-- ---------------------------------------------------------------------------
alter table public.raw_items enable row level security;
alter table public.daily_summaries enable row level security;
alter table public.ideas enable row level security;
alter table public.outreach_emails enable row level security;
alter table public.device_tokens enable row level security;
alter table public.app_admins enable row level security;

-- ---------------------------------------------------------------------------
-- Explicit least-privilege table & column grants
-- ---------------------------------------------------------------------------
revoke all on table public.raw_items from anon, authenticated;
revoke all on table public.app_admins from anon, authenticated;

revoke all on table public.daily_summaries from anon, authenticated;
grant select on table public.daily_summaries to authenticated;

revoke all on table public.ideas from anon, authenticated;
grant select on table public.ideas to authenticated;
grant update (user_status) on table public.ideas to authenticated;

revoke all on table public.outreach_emails from anon, authenticated;
grant select on table public.outreach_emails to authenticated;
grant update (subject, body, status) on table public.outreach_emails to authenticated;

revoke all on table public.device_tokens from anon, authenticated;
grant select, insert, update, delete on table public.device_tokens to authenticated;

-- Ensure service_role retains full access (default in Supabase, explicit for clarity)
grant all on table public.raw_items to service_role;
grant all on table public.daily_summaries to service_role;
grant all on table public.ideas to service_role;
grant all on table public.outreach_emails to service_role;
grant all on table public.device_tokens to service_role;
grant all on table public.app_admins to service_role;

-- ---------------------------------------------------------------------------
-- RLS Policies
-- ---------------------------------------------------------------------------

-- raw_items: deny all anon/authenticated access (no permissive policies)
drop policy if exists raw_items_deny_all on public.raw_items;
create policy raw_items_deny_all
  on public.raw_items
  for all
  to anon, authenticated
  using (false)
  with check (false);

-- app_admins: deny all anon/authenticated access (no permissive policies)
drop policy if exists app_admins_deny_all on public.app_admins;
create policy app_admins_deny_all
  on public.app_admins
  for all
  to anon, authenticated
  using (false)
  with check (false);

-- daily_summaries: SELECT only for app_admins
drop policy if exists daily_summaries_admin_select on public.daily_summaries;
create policy daily_summaries_admin_select
  on public.daily_summaries
  for select
  to authenticated
  using (public.is_app_admin());

-- ideas: SELECT for app_admins; UPDATE (user_status only) for app_admins
drop policy if exists ideas_admin_select on public.ideas;
create policy ideas_admin_select
  on public.ideas
  for select
  to authenticated
  using (public.is_app_admin());

drop policy if exists ideas_admin_update_user_status on public.ideas;
create policy ideas_admin_update_user_status
  on public.ideas
  for update
  to authenticated
  using (public.is_app_admin())
  with check (public.is_app_admin());

-- outreach_emails: SELECT for app_admins; UPDATE subject/body/skip only when ready
drop policy if exists outreach_emails_admin_select on public.outreach_emails;
create policy outreach_emails_admin_select
  on public.outreach_emails
  for select
  to authenticated
  using (public.is_app_admin());

drop policy if exists outreach_emails_admin_update_ready on public.outreach_emails;
create policy outreach_emails_admin_update_ready
  on public.outreach_emails
  for update
  to authenticated
  using (public.is_app_admin() and status = 'ready')
  with check (public.is_app_admin() and status in ('ready', 'skipped'));

-- device_tokens: CRUD strictly for own row AND user must be in app_admins
drop policy if exists device_tokens_admin_select on public.device_tokens;
create policy device_tokens_admin_select
  on public.device_tokens
  for select
  to authenticated
  using (owner_id = auth.uid() and public.is_app_admin());

drop policy if exists device_tokens_admin_insert on public.device_tokens;
create policy device_tokens_admin_insert
  on public.device_tokens
  for insert
  to authenticated
  with check (owner_id = auth.uid() and public.is_app_admin());

drop policy if exists device_tokens_admin_update on public.device_tokens;
create policy device_tokens_admin_update
  on public.device_tokens
  for update
  to authenticated
  using (owner_id = auth.uid() and public.is_app_admin())
  with check (owner_id = auth.uid() and public.is_app_admin());

drop policy if exists device_tokens_admin_delete on public.device_tokens;
create policy device_tokens_admin_delete
  on public.device_tokens
  for delete
  to authenticated
  using (owner_id = auth.uid() and public.is_app_admin());
