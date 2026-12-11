-- Subscription plans. Only the convora-ai function (service role) touches
-- these tables; RLS with no policies keeps the public keys out.

-- What a user has bought, written by the RevenueCat webhook.
create table if not exists public.entitlements (
  user_id text primary key,
  plan text not null check (plan in ('free', 'pro', 'ultra')),
  expires_at timestamptz,
  source text,
  updated_at timestamptz not null default now()
);
alter table public.entitlements enable row level security;
revoke all on public.entitlements from anon, authenticated;

-- Plans given by hand: testers, the owner.
create table if not exists public.plan_overrides (
  user_id text primary key,
  plan text not null check (plan in ('free', 'pro', 'ultra')),
  until timestamptz not null,
  note text
);
alter table public.plan_overrides enable row level security;
revoke all on public.plan_overrides from anon, authenticated;

-- AI use per user per calendar month (UTC).
create table if not exists public.usage (
  user_id text not null,
  month date not null,
  transcriptions integer not null default 0,
  minutes numeric not null default 0,
  messages integer not null default 0,
  primary key (user_id, month)
);
alter table public.usage enable row level security;
revoke all on public.usage from anon, authenticated;

-- Adds to this month's counters in one statement and returns the totals.
create or replace function public.usage_add(
  p_user text,
  p_transcriptions integer,
  p_minutes numeric,
  p_messages integer
) returns table (transcriptions integer, minutes numeric, messages integer)
language sql
set search_path = public
as $$
  insert into usage as u (user_id, month, transcriptions, minutes, messages)
  values (p_user, date_trunc('month', now() at time zone 'utc')::date,
          p_transcriptions, p_minutes, p_messages)
  on conflict (user_id, month) do update set
    transcriptions = u.transcriptions + excluded.transcriptions,
    minutes = u.minutes + excluded.minutes,
    messages = u.messages + excluded.messages
  returning u.transcriptions, u.minutes, u.messages;
$$;
revoke execute on function public.usage_add(text, integer, numeric, integer)
  from public, anon, authenticated;
grant execute on function public.usage_add(text, integer, numeric, integer)
  to service_role;
