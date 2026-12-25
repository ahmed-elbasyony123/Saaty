-- Sync tables for multi-device use (#34, PR 1).
--
-- Everything here follows the conventions already in supabase_schema.sql:
-- a public table, `user_id` as text, RLS scoped to `auth.jwt() ->> 'sub'`,
-- the same grants, and `if not exists` so the migration is re-runnable.
--
-- The client treats a missing table as `skipped` rather than an error, so this
-- can be applied after the app ships without breaking older clients.

-- Goals need the sub-hour minutes the local schema already tracks: logging
-- hours only loses every session that was not a whole hour.
alter table public.saaty_goals
  add column if not exists logged_minutes integer not null default 0;

update public.saaty_goals
   set logged_minutes = coalesce(logged_hours, 0) * 60
 where logged_minutes = 0;

-- Pomodoro sessions, with the same last-write-wins stamp and tombstone the
-- local SQLite table now carries. task_text is stored E2EE-encrypted by the
-- client, so it stays ciphertext here.
create table if not exists public.saaty_pomodoro_sessions (
  id text primary key,
  user_id text not null default (auth.jwt() ->> 'sub'),
  date text not null,
  started_at bigint not null,
  duration_minutes integer not null,
  goal_id text,
  milestone_id text,
  task_text text,
  is_manual boolean not null default false,
  xp_earned integer not null default 0,
  hard_mode boolean not null default false,
  segments_json jsonb,
  updated_at bigint not null default 0,
  deleted_at bigint
);

-- Preferences and wallet live in one row per user but keep independent stamps:
-- a wallet change on the phone must not make an older prefs blob win on the
-- desktop, and the other way round.
create table if not exists public.saaty_user_prefs (
  user_id text primary key default (auth.jwt() ->> 'sub'),
  prefs jsonb not null default '{}'::jsonb,
  wallet jsonb not null default '{}'::jsonb,
  prefs_updated_at bigint not null default 0,
  wallet_updated_at bigint not null default 0
);

-- user_id is text everywhere else in this schema. A Clerk subject looks like
-- `user_2abc…` and an offline install uses `u_<hex>`; neither is a uuid, so a
-- uuid column would reject every insert. Projects that already ran an earlier
-- copy of this file with `uuid` are converted in place.
alter table public.saaty_pomodoro_sessions alter column user_id drop default;
alter table public.saaty_pomodoro_sessions
  alter column user_id type text using user_id::text;
alter table public.saaty_pomodoro_sessions
  alter column user_id set default (auth.jwt() ->> 'sub');

alter table public.saaty_user_prefs alter column user_id drop default;
alter table public.saaty_user_prefs
  alter column user_id type text using user_id::text;
alter table public.saaty_user_prefs
  alter column user_id set default (auth.jwt() ->> 'sub');

create index if not exists saaty_pomodoro_sessions_user_idx
  on public.saaty_pomodoro_sessions (user_id, started_at desc);

-- Projects created in 2026 do not expose new tables to the Data API by
-- default, so the new tables need the same grants the older ones carry.
grant select, insert, update, delete
  on table public.saaty_pomodoro_sessions, public.saaty_user_prefs
  to anon, authenticated;

alter table public.saaty_pomodoro_sessions enable row level security;
alter table public.saaty_user_prefs enable row level security;

drop policy if exists saaty_pomodoro_sessions_owner
  on public.saaty_pomodoro_sessions;
create policy saaty_pomodoro_sessions_owner on public.saaty_pomodoro_sessions
  for all
  to authenticated
  using (user_id = ((select auth.jwt()) ->> 'sub'))
  with check (user_id = ((select auth.jwt()) ->> 'sub'));

drop policy if exists saaty_user_prefs_owner on public.saaty_user_prefs;
create policy saaty_user_prefs_owner on public.saaty_user_prefs
  for all
  to authenticated
  using (user_id = ((select auth.jwt()) ->> 'sub'))
  with check (user_id = ((select auth.jwt()) ->> 'sub'));
