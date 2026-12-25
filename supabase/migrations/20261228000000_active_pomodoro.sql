-- Live cross-device Pomodoro state and hand-off count telemetry.
--
-- saaty_active_pomodoro holds at most one in-flight session per signed-in user.
-- History remains strictly in saaty_pomodoro_sessions so XP, streaks, quests,
-- and achievements never need to filter out half-finished rows.
--
-- All ownership writes use compare-and-swap on (user_id, rev, owner_device).
-- Only the authenticated role is granted access; anon has no privileges here.
-- Re-runnable and strictly additive.

create table if not exists public.saaty_active_pomodoro (
  user_id text primary key default (auth.jwt() ->> 'sub'),
  session_id text not null,
  owner_device text not null,
  owner_platform text,
  state jsonb not null,
  rev bigint not null default 0,
  owner_heartbeat_at bigint not null default 0,
  handoff_state text not null default 'none',
  handoff_by_device text,
  handoff_at bigint,
  updated_at bigint not null default 0,
  deleted_at bigint
);

alter table public.saaty_active_pomodoro
  drop constraint if exists saaty_active_pomodoro_platform_domain,
  drop constraint if exists saaty_active_pomodoro_handoff_state_domain;

alter table public.saaty_active_pomodoro
  add constraint saaty_active_pomodoro_platform_domain
    check (
      owner_platform is null
      or owner_platform in ('android', 'windows', 'ios', 'macos', 'linux')
    ),
  add constraint saaty_active_pomodoro_handoff_state_domain
    check (handoff_state in ('none', 'requested'));

-- Telemetry: how many times a finished session changed device via hand-off.
-- Nullable with no default so pre-existing rows read back NULL rather than 0.
alter table public.saaty_pomodoro_sessions
  add column if not exists handoff_count integer;

alter table public.saaty_pomodoro_sessions
  drop constraint if exists saaty_pomodoro_handoff_count_nonneg;

alter table public.saaty_pomodoro_sessions
  add constraint saaty_pomodoro_handoff_count_nonneg
    check (handoff_count is null or handoff_count >= 0);

-- Restrict Data API access strictly to authenticated users.
revoke all on table public.saaty_active_pomodoro from anon;
grant select, insert, update, delete
  on table public.saaty_active_pomodoro
  to authenticated;

alter table public.saaty_active_pomodoro enable row level security;

-- Single canonical owner policy in InitPlan-safe double-parenthesised form.
drop policy if exists saaty_active_pomodoro_owner
  on public.saaty_active_pomodoro;
create policy saaty_active_pomodoro_owner
  on public.saaty_active_pomodoro
  for all
  to authenticated
  using (user_id = ((select auth.jwt()) ->> 'sub'))
  with check (user_id = ((select auth.jwt()) ->> 'sub'));

-- Enable Realtime postgres_changes streaming for the active session row.
do $$
begin
  if not exists (
    select 1
      from pg_publication_tables
     where pubname = 'supabase_realtime'
       and schemaname = 'public'
       and tablename = 'saaty_active_pomodoro'
  ) then
    alter publication supabase_realtime add table public.saaty_active_pomodoro;
  end if;
end
$$;
