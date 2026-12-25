-- Habits and habit check-ins (#103).
--
-- Same conventions as 20261225000000_countdowns.sql: public tables, `user_id`
-- as text defaulting to the JWT subject, RLS scoped to the owner, the same
-- grants, and `if not exists` so the migration is re-runnable. A client that
-- predates this file treats the missing table as `skipped`, not as an error.

create table if not exists public.saaty_habits (
  id text primary key,
  user_id text not null default (auth.jwt() ->> 'sub'),
  name text not null,
  emoji text,
  target_per_week integer not null default 7,
  position integer not null default 0,
  created_at bigint not null default 0,
  updated_at bigint not null default 0,
  archived_at bigint,
  deleted_at bigint
);

create table if not exists public.saaty_habit_checkins (
  id text primary key,
  user_id text not null default (auth.jwt() ->> 'sub'),
  habit_id text not null,
  date text not null,
  updated_at bigint not null default 0,
  deleted_at bigint
);

-- user_id is text everywhere else in this schema; a Clerk subject is not a
-- uuid, so a uuid column would reject every insert.
alter table public.saaty_habits alter column user_id drop default;
alter table public.saaty_habits
  alter column user_id type text using user_id::text;
alter table public.saaty_habits
  alter column user_id set default (auth.jwt() ->> 'sub');

alter table public.saaty_habit_checkins alter column user_id drop default;
alter table public.saaty_habit_checkins
  alter column user_id type text using user_id::text;
alter table public.saaty_habit_checkins
  alter column user_id set default (auth.jwt() ->> 'sub');

create index if not exists saaty_habits_user_idx
  on public.saaty_habits (user_id, position);

-- One habit cannot be ticked twice on one day. The client enforces this with
-- the row id and the local unique index; this is the same rule on the server.
create unique index if not exists saaty_habit_checkins_day_idx
  on public.saaty_habit_checkins (habit_id, date);

create index if not exists saaty_habit_checkins_user_date_idx
  on public.saaty_habit_checkins (user_id, date);

grant select, insert, update, delete
  on table public.saaty_habits
  to anon, authenticated;

grant select, insert, update, delete
  on table public.saaty_habit_checkins
  to anon, authenticated;

alter table public.saaty_habits enable row level security;
alter table public.saaty_habit_checkins enable row level security;

drop policy if exists saaty_habits_owner on public.saaty_habits;
create policy saaty_habits_owner on public.saaty_habits
  for all to authenticated
  -- `((select auth.jwt()) ->> 'sub')`: the subselect wraps the function call
  -- alone, so it is evaluated once per statement rather than once per row, and
  -- the Supabase advisor accepts this shape.
  using (user_id = ((select auth.jwt()) ->> 'sub'))
  with check (user_id = ((select auth.jwt()) ->> 'sub'));

drop policy if exists saaty_habit_checkins_owner on public.saaty_habit_checkins;
create policy saaty_habit_checkins_owner on public.saaty_habit_checkins
  for all to authenticated
  -- `((select auth.jwt()) ->> 'sub')`: the subselect wraps the function call
  -- alone, so it is evaluated once per statement rather than once per row, and
  -- the Supabase advisor accepts this shape.
  using (user_id = ((select auth.jwt()) ->> 'sub'))
  with check (user_id = ((select auth.jwt()) ->> 'sub'));
