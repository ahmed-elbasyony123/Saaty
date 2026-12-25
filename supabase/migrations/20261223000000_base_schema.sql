-- نفّذ هذا الكود في SQL Editor داخل مشروعك المجاني على Supabase لتفعيل المزامنة السحابية:
create table if not exists public.saaty_entries (
  id text primary key,
  user_id text not null default 'default_user',
  date text not null,
  hour integer not null,
  text text not null,
  category text not null,
  mood text not null,
  goal_id text,
  updated_at bigint not null,
  deleted_at bigint
);

-- For projects created before version 10: add the soft-delete column.
alter table public.saaty_entries add column if not exists deleted_at bigint;

create index if not exists idx_saaty_entries_user_date
  on public.saaty_entries (user_id, date);

-- الدوري الأسبوعي: كل صف مرتبط بيوم الاثنين الخاص بالأسبوع (week_start).
create table if not exists public.saaty_leaderboard (
  user_id text primary key,
  display_name text not null,
  avatar_emoji text not null default '🔥',
  xp integer not null default 0,
  streak_days integer not null default 0,
  week_start text not null default '',
  updated_at bigint not null
);

-- For projects created before the weekly league update:
alter table public.saaty_leaderboard add column if not exists week_start text not null default '';

create index if not exists idx_saaty_leaderboard_week_xp
  on public.saaty_leaderboard (week_start, xp desc);

-- Projects created in 2026 do not expose new tables to the Data API by default.
-- These grants make the two tables reachable with the anon key (no RLS yet).
grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on table public.saaty_entries to anon, authenticated;
grant select, insert, update, delete on table public.saaty_leaderboard to anon, authenticated;

-- ===== Clerk login + Row Level Security =====
-- Run this part after you add Clerk as a Third-Party Auth provider in Supabase
-- and activate the Supabase integration in Clerk. The Clerk session token
-- carries the Clerk user id in its "sub" claim.
-- After RLS is on, the anon key alone cannot read or write these tables.
--
-- Every policy compares the owner column to `((select auth.jwt()) ->> 'sub')`.
-- The nesting matters: the subselect must wrap the function call alone, which
-- is the shape Postgres turns into a once-per-statement InitPlan and the shape
-- Supabase's advisor accepts. Wrapping the whole `->> 'sub'` expression in the
-- subselect returns the same value but is still reported as a per-row call.
alter table public.saaty_entries enable row level security;
alter table public.saaty_leaderboard enable row level security;

-- Journal entries: each user reads and writes only their own rows.
drop policy if exists "saaty_entries_owner" on public.saaty_entries;
create policy "saaty_entries_owner" on public.saaty_entries
  for all
  to authenticated
  using (user_id = ((select auth.jwt()) ->> 'sub'))
  with check (user_id = ((select auth.jwt()) ->> 'sub'));

-- Weekly league: every signed-in user can read all players.
drop policy if exists "saaty_leaderboard_read" on public.saaty_leaderboard;
create policy "saaty_leaderboard_read" on public.saaty_leaderboard
  for select
  to authenticated
  using (true);

-- ===== Goals sync =====
create table if not exists public.saaty_goals (
  id text primary key,
  user_id text not null default 'default_user',
  title text not null,
  category text not null,
  target_hours integer not null default 10,
  logged_hours integer not null default 0,
  deadline text,
  last_worked_date text,
  milestones jsonb not null default '[]'::jsonb,
  updated_at bigint not null,
  deleted_at bigint
);

create index if not exists idx_saaty_goals_user
  on public.saaty_goals (user_id);

grant select, insert, update, delete on table public.saaty_goals to anon, authenticated;
alter table public.saaty_goals enable row level security;

drop policy if exists "saaty_goals_owner" on public.saaty_goals;
create policy "saaty_goals_owner" on public.saaty_goals
  for all
  to authenticated
  using (user_id = ((select auth.jwt()) ->> 'sub'))
  with check (user_id = ((select auth.jwt()) ->> 'sub'));

-- ===== Health logs sync =====
create table if not exists public.saaty_health_logs (
  date text not null,
  user_id text not null default 'default_user',
  sleep_hours double precision not null default 7,
  steps integer not null default 0,
  activity_minutes integer not null default 0,
  updated_at bigint not null,
  primary key (user_id, date)
);

create index if not exists idx_saaty_health_logs_user
  on public.saaty_health_logs (user_id);

grant select, insert, update, delete on table public.saaty_health_logs to anon, authenticated;
alter table public.saaty_health_logs enable row level security;

drop policy if exists "saaty_health_logs_owner" on public.saaty_health_logs;
create policy "saaty_health_logs_owner" on public.saaty_health_logs
  for all
  to authenticated
  using (user_id = ((select auth.jwt()) ->> 'sub'))
  with check (user_id = ((select auth.jwt()) ->> 'sub'));

-- Weekly league: each user writes only their own row.
drop policy if exists "saaty_leaderboard_insert" on public.saaty_leaderboard;
create policy "saaty_leaderboard_insert" on public.saaty_leaderboard
  for insert
  to authenticated
  with check (user_id = ((select auth.jwt()) ->> 'sub'));

drop policy if exists "saaty_leaderboard_update" on public.saaty_leaderboard;
create policy "saaty_leaderboard_update" on public.saaty_leaderboard
  for update
  to authenticated
  using (user_id = ((select auth.jwt()) ->> 'sub'))
  with check (user_id = ((select auth.jwt()) ->> 'sub'));

-- Account reset deletes the league row (CloudSyncService.deleteAllForUser), so
-- the table needs its own delete policy: the insert and update policies above do
-- not cover DELETE, and with RLS on, a delete that no policy allows removes
-- nothing and still answers 204 - the reset reports success while the row stays.
drop policy if exists "saaty_leaderboard_delete" on public.saaty_leaderboard;
create policy "saaty_leaderboard_delete" on public.saaty_leaderboard
  for delete
  to authenticated
  using (user_id = ((select auth.jwt()) ->> 'sub'));

-- ===== غرف التركيز الجماعي (Clerk + RLS) =====
create table if not exists public.saaty_focus_rooms (
  id text primary key,
  code text not null unique,
  title text not null,
  emoji text not null default '🚀',
  duration_min integer not null default 25,
  owner_id text not null,
  is_private boolean not null default false,
  created_at bigint not null,
  updated_at bigint not null
);

create index if not exists idx_saaty_focus_rooms_public
  on public.saaty_focus_rooms (is_private, created_at desc);

create table if not exists public.saaty_room_members (
  room_id text not null references public.saaty_focus_rooms (id) on delete cascade,
  user_id text not null,
  display_name text not null,
  avatar_emoji text not null default '🔥',
  status_text text not null default 'يركّز الآن 🔥',
  joined_at bigint not null,
  last_seen_at bigint not null,
  primary key (room_id, user_id)
);

create index if not exists idx_saaty_room_members_active
  on public.saaty_room_members (room_id, last_seen_at desc);

grant select, insert, update, delete on table public.saaty_focus_rooms to authenticated;
grant select, insert, update, delete on table public.saaty_room_members to authenticated;

alter table public.saaty_focus_rooms enable row level security;
alter table public.saaty_room_members enable row level security;

drop policy if exists "saaty_focus_rooms_read" on public.saaty_focus_rooms;
create policy "saaty_focus_rooms_read" on public.saaty_focus_rooms
  for select to authenticated using (true);

drop policy if exists "saaty_focus_rooms_insert" on public.saaty_focus_rooms;
create policy "saaty_focus_rooms_insert" on public.saaty_focus_rooms
  for insert to authenticated
  with check (owner_id = ((select auth.jwt()) ->> 'sub'));

drop policy if exists "saaty_focus_rooms_update" on public.saaty_focus_rooms;
create policy "saaty_focus_rooms_update" on public.saaty_focus_rooms
  for update to authenticated
  using (owner_id = ((select auth.jwt()) ->> 'sub'))
  with check (owner_id = ((select auth.jwt()) ->> 'sub'));

drop policy if exists "saaty_focus_rooms_delete" on public.saaty_focus_rooms;
create policy "saaty_focus_rooms_delete" on public.saaty_focus_rooms
  for delete to authenticated
  using (owner_id = ((select auth.jwt()) ->> 'sub'));

drop policy if exists "saaty_room_members_read" on public.saaty_room_members;
create policy "saaty_room_members_read" on public.saaty_room_members
  for select to authenticated using (true);

drop policy if exists "saaty_room_members_insert" on public.saaty_room_members;
create policy "saaty_room_members_insert" on public.saaty_room_members
  for insert to authenticated
  with check (user_id = ((select auth.jwt()) ->> 'sub'));

drop policy if exists "saaty_room_members_update" on public.saaty_room_members;
create policy "saaty_room_members_update" on public.saaty_room_members
  for update to authenticated
  using (user_id = ((select auth.jwt()) ->> 'sub'))
  with check (user_id = ((select auth.jwt()) ->> 'sub'));

drop policy if exists "saaty_room_members_delete" on public.saaty_room_members;
create policy "saaty_room_members_delete" on public.saaty_room_members
  for delete to authenticated
  using (user_id = ((select auth.jwt()) ->> 'sub'));
