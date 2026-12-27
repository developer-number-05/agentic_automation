-- Startup & Client Scout — Commented Baseline Seed Template
--
-- PURPOSE:
--   Schema-valid example inserts for local inspection and smoke-testing RLS
--   after applying `0001_initial_schema.sql`.
--
-- SAFETY RULE:
--   All statements below are COMMENTED OUT by default and use explicit
--   `example.invalid` placeholder URLs/emails. Replace them with real quotes,
--   real verified URLs, and real contact details from `hunter.py` before
--   running against a live database. Never commit real personal emails or
--   fabricated leads.

/*
-- 1. raw_items (service_role / SQL Editor only)
insert into public.raw_items (
  source,
  item_type,
  title,
  author,
  source_url,
  posted_at,
  engagement_json,
  verbatim_text,
  status,
  run_id
) values (
  'hn_who_is_hiring',
  'hiring',
  '[PLACEHOLDER] Replace with real post title',
  '[PLACEHOLDER_AUTHOR]',
  'https://example.invalid/raw-item-1',
  now(),
  '{"points": 0, "comments": 0}'::jsonb,
  '[PLACEHOLDER] Paste verbatim quote copied from the real source URL.',
  'new',
  gen_random_uuid()
)
on conflict (source_url) do nothing;

-- 2. daily_summaries
insert into public.daily_summaries (
  run_date,
  pass_count,
  hold_count,
  killed_count,
  rising_count,
  emails_ready_count,
  best_quote,
  best_quote_url,
  blocked_sources,
  summary_text
) values (
  current_date,
  1,
  0,
  0,
  0,
  1,
  '[PLACEHOLDER] Best verbatim quote from the overnight run.',
  'https://example.invalid/raw-item-1',
  '{}',
  '[PLACEHOLDER] Concise morning summary text for the Flutter inbox.'
)
on conflict (run_date) do nothing;

-- 3. ideas
insert into public.ideas (
  run_date,
  problem_key,
  status,
  name,
  pitch,
  target_buyer,
  quotes_json,
  competitors_json,
  gap,
  score,
  score_breakdown,
  price_idea,
  core_feature,
  skip_list,
  tech_stack,
  plan_14_day,
  first_10_customers,
  outreach_template,
  biggest_risk,
  how_it_dies,
  cheapest_test,
  primary_source_url,
  user_status
) values (
  current_date,
  'example-problem-key',
  'pass',
  '[PLACEHOLDER] Idea Name',
  '[PLACEHOLDER] One-line pitch tied to real evidence.',
  '[PLACEHOLDER] Target buyer role & company type.',
  '[{"quote": "[PLACEHOLDER] Verbatim quote", "url": "https://example.invalid/raw-item-1"}]'::jsonb,
  '[]'::jsonb,
  '[PLACEHOLDER] Specific gap observed in existing tools.',
  18,
  '{"pain": 4, "urgency": 4, "budget": 3, "reachability": 4, "build_speed": 3}'::jsonb,
  '$99/mo',
  '[PLACEHOLDER] Single core MVP feature.',
  '[PLACEHOLDER] Features explicitly skipped for v1.',
  'Flutter, Supabase, Python',
  '[PLACEHOLDER] 14-day build & validation outline.',
  '[PLACEHOLDER] How to reach the first 10 real buyers.',
  '[PLACEHOLDER] Short draft outreach template referencing the quote.',
  '[PLACEHOLDER] Biggest execution or distribution risk.',
  '[PLACEHOLDER] Primary failure mode.',
  '[PLACEHOLDER] Cheapest 48-hour validation test.',
  'https://example.invalid/idea-source-1',
  'new'
)
on conflict (primary_source_url) do nothing;

-- 4. outreach_emails (draft only — status starts at 'ready')
insert into public.outreach_emails (
  run_date,
  lead_name,
  to_email,
  market,
  source_url,
  source_quote,
  budget_signal,
  subject,
  body,
  status
) values (
  current_date,
  '[PLACEHOLDER] Lead Name',
  'lead@example.invalid',
  '[PLACEHOLDER] Market / Segment',
  'https://example.invalid/lead-source-1',
  '[PLACEHOLDER] Verbatim quote from the lead.',
  '[PLACEHOLDER] Observed budget or hiring signal.',
  '[PLACEHOLDER] Draft subject line',
  '[PLACEHOLDER] Short, honest draft body referencing the real source quote.',
  'ready'
)
on conflict (source_url) do nothing;

-- 5. device_tokens (replace UUID with an owner present in public.app_admins)
-- insert into public.device_tokens (owner_id, fcm_token, platform)
-- values ('<YOUR_AUTH_USER_UUID>', 'placeholder-fcm-token', 'android')
-- on conflict (fcm_token) do nothing;
*/
