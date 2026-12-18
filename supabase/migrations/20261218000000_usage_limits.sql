-- Security fixes (18 Dec 2026):
-- - Summaries and rewrites (script conversion, translation) get monthly
--   counters of their own, like transcriptions and messages.
-- - usage_take() checks a limit and counts the use in one statement, so
--   requests sent at the same moment can't all pass a check before any of
--   them is counted.
-- - Deleting an account keeps this month's counts, marked deleted, until
--   the month ends, so deleting the data can't reset a plan's limits.
-- - chats gets the same revoke as every other table.

alter table public.usage
  add column if not exists summaries integer not null default 0,
  add column if not exists rewrites integer not null default 0,
  add column if not exists deleted boolean not null default false;

-- Takes p_amount of p_kind from this month's allowance of p_user: true
-- when it fits under p_limit (null: no limit) and was counted, false when
-- it would go over and nothing was counted. A negative p_amount gives use
-- back (after a failed request) and always succeeds.
create or replace function public.usage_take(
  p_user text,
  p_kind text,
  p_amount numeric,
  p_limit numeric
) returns boolean
language plpgsql
set search_path = public
as $$
declare
  m date := date_trunc('month', now() at time zone 'utc')::date;
  ok boolean;
begin
  if p_kind not in ('transcriptions', 'minutes', 'messages', 'summaries', 'rewrites') then
    raise exception 'unknown usage kind %', p_kind;
  end if;
  insert into usage (user_id, month) values (p_user, m)
    on conflict (user_id, month) do nothing;
  execute format(
    'update usage set %1$I = greatest(0, %1$I + $1) ' ||
    'where user_id = $2 and month = $3 ' ||
    'and ($1 < 0 or $4 is null or %1$I + $1 <= $4) returning true',
    p_kind
  ) into ok using p_amount, p_user, m, p_limit;
  -- Now and then, drop the counts of deleted accounts from past months.
  if random() < 0.01 then
    delete from usage where deleted and month < m;
  end if;
  return coalesce(ok, false);
end;
$$;
revoke execute on function public.usage_take(text, text, numeric, numeric)
  from public, anon, authenticated;
grant execute on function public.usage_take(text, text, numeric, numeric)
  to service_role;

revoke all on public.chats from anon, authenticated;
