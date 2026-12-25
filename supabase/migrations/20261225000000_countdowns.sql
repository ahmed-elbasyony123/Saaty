-- Countdown dates (#101).
--
-- Same conventions as 20261224000000_sync_tables.sql: a public table, `user_id`
-- as text defaulting to the JWT subject, RLS scoped to the owner, the same
-- grants, and `if not exists` so the migration is re-runnable. A client that
-- predates this file treats the missing table as `skipped`, not as an error.
create table if not exists public.saaty_countdowns (
  id text primary key,
  user_id text not null default (auth.jwt() ->> 'sub'),
  title text not null,
  date text not null,
  emoji text,
  position integer not null default 0,
  updated_at bigint not null default 0,
  deleted_at bigint
);

-- user_id is text everywhere else in this schema; a Clerk subject is not a
-- uuid, so a uuid column would reject every insert.
alter table public.saaty_countdowns alter column user_id drop default;
alter table public.saaty_countdowns
  alter column user_id type text using user_id::text;
alter table public.saaty_countdowns
  alter column user_id set default (auth.jwt() ->> 'sub');

create index if not exists saaty_countdowns_user_idx
  on public.saaty_countdowns (user_id, date);

grant select, insert, update, delete
  on table public.saaty_countdowns
  to anon, authenticated;

alter table public.saaty_countdowns enable row level security;

drop policy if exists saaty_countdowns_owner on public.saaty_countdowns;
create policy saaty_countdowns_owner on public.saaty_countdowns
  for all to authenticated
  -- `((select auth.jwt()) ->> 'sub')`: the subselect wraps the function call
  -- alone, so it is evaluated once per statement rather than once per row, and
  -- the Supabase advisor accepts this shape.
  using (user_id = ((select auth.jwt()) ->> 'sub'))
  with check (user_id = ((select auth.jwt()) ->> 'sub'));
