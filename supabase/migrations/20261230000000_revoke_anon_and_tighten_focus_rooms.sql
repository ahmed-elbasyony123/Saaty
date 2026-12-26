-- Revoke anon privileges on legacy Saaty tables and tighten Focus Rooms RLS.
--
-- Strictly additive/hardening and re-runnable.
--
-- 1. Revokes all privileges from `anon` on the 11 pre-v1.8.6 tables (matching
--    `saaty_active_pomodoro`, which already did this). The app only syncs when
--    signed in via Clerk, so `anon` never needs access to any table.
-- 2. Introduces SECURITY DEFINER helpers (`set search_path = ''`) to avoid
--    policy recursion between `saaty_focus_rooms` and `saaty_room_members`:
--      - `saaty_is_room_member(p_room_id)`
--      - `saaty_can_view_room(p_room_id)`
--      - `saaty_find_focus_room_by_code(p_code)` for joining a private room
--        when the caller knows its exact code, without allowing enumeration.
-- 3. Replaces the broad `using (true)` SELECT policies on `saaty_focus_rooms`
--    and `saaty_room_members` with scoped policies using the InitPlan-safe
--    `((select auth.jwt()) ->> 'sub')` expression.

begin;

do $$
declare
  tbl text;
begin
  foreach tbl in array array[
    'saaty_entries',
    'saaty_goals',
    'saaty_health_logs',
    'saaty_pomodoro_sessions',
    'saaty_user_prefs',
    'saaty_countdowns',
    'saaty_habits',
    'saaty_habit_checkins',
    'saaty_leaderboard',
    'saaty_focus_rooms',
    'saaty_room_members',
    'saaty_active_pomodoro'
  ]
  loop
    if to_regclass('public.' || tbl) is not null then
      execute format('revoke all on table public.%I from anon', tbl);
    else
      raise notice 'skipped revoke on %: table does not exist', tbl;
    end if;
  end loop;
end $$;

do $$
begin
  if to_regclass('public.saaty_focus_rooms') is not null
     and to_regclass('public.saaty_room_members') is not null then

    create or replace function public.saaty_is_room_member(p_room_id text)
    returns boolean
    language sql
    stable
    security definer
    set search_path = ''
    as $fn$
      select exists (
        select 1
          from public.saaty_room_members m
         where m.room_id = p_room_id
           and m.user_id = ((select auth.jwt()) ->> 'sub')
      );
    $fn$;

    revoke all on function public.saaty_is_room_member(text) from public, anon;
    grant execute on function public.saaty_is_room_member(text) to authenticated;

    create or replace function public.saaty_can_view_room(p_room_id text)
    returns boolean
    language sql
    stable
    security definer
    set search_path = ''
    as $fn$
      select exists (
        select 1
          from public.saaty_focus_rooms r
         where r.id = p_room_id
           and (
             r.is_private = false
             or r.owner_id = ((select auth.jwt()) ->> 'sub')
           )
      )
      or public.saaty_is_room_member(p_room_id);
    $fn$;

    revoke all on function public.saaty_can_view_room(text) from public, anon;
    grant execute on function public.saaty_can_view_room(text) to authenticated;

    create or replace function public.saaty_find_focus_room_by_code(p_code text)
    returns setof public.saaty_focus_rooms
    language sql
    stable
    security definer
    set search_path = ''
    as $fn$
      select r.*
        from public.saaty_focus_rooms r
       where length(trim(coalesce(p_code, ''))) >= 4
         and upper(trim(r.code)) = upper(trim(p_code))
       limit 1;
    $fn$;

    revoke all on function public.saaty_find_focus_room_by_code(text) from public, anon;
    grant execute on function public.saaty_find_focus_room_by_code(text) to authenticated;

    drop policy if exists saaty_focus_rooms_read on public.saaty_focus_rooms;
    create policy saaty_focus_rooms_read on public.saaty_focus_rooms
      for select
      to authenticated
      using (
        is_private = false
        or owner_id = ((select auth.jwt()) ->> 'sub')
        or public.saaty_is_room_member(id)
      );

    drop policy if exists saaty_room_members_read on public.saaty_room_members;
    create policy saaty_room_members_read on public.saaty_room_members
      for select
      to authenticated
      using (
        user_id = ((select auth.jwt()) ->> 'sub')
        or public.saaty_can_view_room(room_id)
      );
  else
    raise notice 'skipped focus room RLS tightening: tables not present';
  end if;
end $$;

commit;
