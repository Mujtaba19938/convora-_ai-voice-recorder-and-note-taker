-- Cloud backup of each user's recordings. Only the convora-ai edge function
-- (service role) reads or writes these; RLS with no policies keeps the
-- public API keys out.

create table public.recordings (
  user_id text not null,          -- Firebase uid, from a verified ID token
  id text not null,               -- the app's recording id
  data jsonb not null,            -- name, duration, date, transcript, summary
  has_audio boolean not null default false,
  updated_at timestamptz not null default now(),
  primary key (user_id, id)
);

alter table public.recordings enable row level security;
revoke all on public.recordings from anon, authenticated;

-- Audio at {uid}/{id}.m4a; private, served through short-lived signed URLs.
insert into storage.buckets (id, name, public, file_size_limit)
values ('recordings', 'recordings', false, 52428800)
on conflict (id) do nothing;
