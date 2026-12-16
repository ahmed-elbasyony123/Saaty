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
  updated_at bigint not null
);

create index if not exists idx_saaty_entries_user_date
  on public.saaty_entries (user_id, date);

create table if not exists public.saaty_leaderboard (
  user_id text primary key,
  display_name text not null,
  avatar_emoji text not null default '🔥',
  xp integer not null default 0,
  streak_days integer not null default 0,
  updated_at bigint not null
);

create index if not exists idx_saaty_leaderboard_xp
  on public.saaty_leaderboard (xp desc);
