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
alter table public.saaty_entries enable row level security;
alter table public.saaty_leaderboard enable row level security;

-- Journal entries: each user reads and writes only their own rows.
drop policy if exists "saaty_entries_owner" on public.saaty_entries;
create policy "saaty_entries_owner" on public.saaty_entries
  for all
  to authenticated
  using (user_id = (select auth.jwt() ->> 'sub'))
  with check (user_id = (select auth.jwt() ->> 'sub'));

-- Weekly league: every signed-in user can read all players.
drop policy if exists "saaty_leaderboard_read" on public.saaty_leaderboard;
create policy "saaty_leaderboard_read" on public.saaty_leaderboard
  for select
  to authenticated
  using (true);

-- Weekly league: each user writes only their own row.
drop policy if exists "saaty_leaderboard_insert" on public.saaty_leaderboard;
create policy "saaty_leaderboard_insert" on public.saaty_leaderboard
  for insert
  to authenticated
  with check (user_id = (select auth.jwt() ->> 'sub'));

drop policy if exists "saaty_leaderboard_update" on public.saaty_leaderboard;
create policy "saaty_leaderboard_update" on public.saaty_leaderboard
  for update
  to authenticated
  using (user_id = (select auth.jwt() ->> 'sub'))
  with check (user_id = (select auth.jwt() ->> 'sub'));
