-- AI chat history, one row per chat, kept per signed-in user. Only the
-- convora-ai function (service role) reads or writes it: RLS is on with no
-- policies, as for recordings. A deleted chat keeps its row with
-- deleted = true and no data, so the deletion reaches the user's other
-- phones instead of the chat coming back from one of them.
create table public.chats (
  user_id text not null,
  id text not null,
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  deleted boolean not null default false,
  primary key (user_id, id)
);
create index chats_user_updated on public.chats (user_id, updated_at desc);
alter table public.chats enable row level security;
