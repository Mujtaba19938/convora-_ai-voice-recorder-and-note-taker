-- Reports users send about AI-made content (Google Play's AI-generated
-- content policy). Only the server (service role) reads or writes them; they
-- are deleted with the account.
create table if not exists public.ai_reports (
  id bigint generated always as identity primary key,
  user_id text not null,
  kind text not null check (kind in ('chat', 'summary', 'notes', 'transcript')),
  recording_id text,
  content text not null check (char_length(content) <= 4000),
  reason text check (char_length(reason) <= 500),
  created_at timestamptz not null default now()
);

create index if not exists ai_reports_user_idx on public.ai_reports (user_id);

alter table public.ai_reports enable row level security;
revoke all on public.ai_reports from anon, authenticated;
