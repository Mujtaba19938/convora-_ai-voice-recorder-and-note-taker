-- Plans given by hand to a Google-verified email address, whatever account
-- id it signs in with. Rows are added in the dashboard, never in this
-- (public) repository.
create table if not exists public.email_plans (
  email text primary key check (email = lower(email)),
  plan text not null check (plan in ('pro', 'ultra')),
  until timestamptz, -- null: no end
  note text,
  created_at timestamptz not null default now()
);
alter table public.email_plans enable row level security;
revoke all on public.email_plans from anon, authenticated;
