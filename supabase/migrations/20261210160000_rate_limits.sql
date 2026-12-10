-- Fixed-window request counters for the convora-ai function. Only the
-- function (service role) touches them; RLS with no policies keeps the
-- public keys out.
create table if not exists public.rate_limits (
  key text not null,
  window_start timestamptz not null,
  hits integer not null default 0,
  primary key (key, window_start)
);
alter table public.rate_limits enable row level security;
revoke all on public.rate_limits from anon, authenticated;

-- Counts one request against each (key, limit, window) and returns 0 when
-- all are within their limit, otherwise the seconds until the first full
-- window resets.
create or replace function public.rate_limit_hit(
  p_keys text[],
  p_limits integer[],
  p_windows integer[]
) returns integer
language plpgsql
set search_path = public
as $$
declare
  i integer;
  w timestamptz;
  n integer;
  retry integer := 0;
begin
  for i in 1 .. coalesce(array_length(p_keys, 1), 0) loop
    w := to_timestamp(floor(extract(epoch from now()) / p_windows[i]) * p_windows[i]);
    insert into rate_limits as r (key, window_start, hits)
    values (p_keys[i], w, 1)
    on conflict (key, window_start) do update set hits = r.hits + 1
    returning hits into n;
    if n > p_limits[i] then
      retry := greatest(
        retry,
        ceil(extract(epoch from (w + make_interval(secs => p_windows[i]) - now())))::integer
      );
    end if;
  end loop;
  -- Now and then, drop windows that ended over two days ago.
  if random() < 0.01 then
    delete from rate_limits where window_start < now() - interval '2 days';
  end if;
  return retry;
end;
$$;
revoke execute on function public.rate_limit_hit(text[], integer[], integer[])
  from public, anon, authenticated;
grant execute on function public.rate_limit_hit(text[], integer[], integer[])
  to service_role;
