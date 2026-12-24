-- Sync tables for multi-device use (#34, PR 1).
--
-- Everything here follows the conventions already in supabase_schema.sql:
-- a public table, `user_id` defaulting to the caller, RLS scoped to
-- `auth.jwt() ->> 'sub'`, and `if not exists` so the migration is re-runnable.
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
  user_id uuid not null default auth.uid(),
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

create index if not exists saaty_pomodoro_sessions_user_idx
  on public.saaty_pomodoro_sessions (user_id, started_at desc);

alter table public.saaty_pomodoro_sessions enable row level security;

drop policy if exists saaty_pomodoro_sessions_owner on public.saaty_pomodoro_sessions;
create policy saaty_pomodoro_sessions_owner on public.saaty_pomodoro_sessions
  using (user_id = (select auth.jwt() ->> 'sub'))
  with check (user_id = (select auth.jwt() ->> 'sub'));

-- Preferences and wallet live in one row per user but keep independent stamps:
-- a wallet change on the phone must not make an older prefs blob win on the
-- desktop, and the other way round.
create table if not exists public.saaty_user_prefs (
  user_id uuid primary key default auth.uid(),
  prefs jsonb not null default '{}'::jsonb,
  wallet jsonb not null default '{}'::jsonb,
  prefs_updated_at bigint not null default 0,
  wallet_updated_at bigint not null default 0
);

alter table public.saaty_user_prefs enable row level security;

drop policy if exists saaty_user_prefs_owner on public.saaty_user_prefs;
create policy saaty_user_prefs_owner on public.saaty_user_prefs
  using (user_id = (select auth.jwt() ->> 'sub'))
  with check (user_id = (select auth.jwt() ->> 'sub'));
