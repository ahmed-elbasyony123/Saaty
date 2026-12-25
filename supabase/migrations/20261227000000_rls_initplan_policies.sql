-- The Saaty policies, canonicalised: one policy per table per command, in the
-- initplan-safe form (20 policies over 11 tables).
--
-- The form is `((select auth.jwt()) ->> 'sub')`, and the nesting matters: the
-- subselect has to wrap the function call alone. #131 first shipped
-- `(select auth.jwt() ->> 'sub')`, where the subselect wraps the whole `->>`
-- expression, and the advisor went on flagging every policy written that way -
-- measured on the live project, 8 flagged and 10 clean, the clean ones being
-- this shape. Both return the same value; only this one is read as a
-- once-per-statement InitPlan.
--
-- Two advisor warnings come from the same history. The project accumulated
-- policies across a schema file and five migrations, and a policy that is
-- dropped and recreated under the same name by a later file is fine, but any
-- extra policy left behind is not: Postgres ORs permissive policies together
-- and evaluates every one of them for every query, which is the "Multiple
-- Permissive Policies" warning. The other warning is a bare `auth.jwt()` in a
-- policy, re-evaluated per row instead of once per statement.
--
-- So this file does not try to patch the current set. It drops every policy on
-- the Saaty tables, whatever it is called and whichever file created it, and
-- recreates the intended set from scratch. That is what makes it correct on a
-- project that has drifted and a difference of nothing on a fresh one.
--
-- Every step is guarded on the table and the column it needs, because a project
-- that never ran supabase_schema.sql is missing six of these tables entirely
-- (entries, goals, health_logs, leaderboard, focus_rooms, room_members) and a
-- single unguarded statement would abort the whole transaction. A skipped table
-- raises a notice instead: run it again after creating that table.
--
-- What each policy grants, so nothing is dropped silently:
--
--   owner tables      one `for all` policy, `user_id = the JWT subject` on both
--                     `using` and `with check`. Full read/write of your own
--                     rows, and no access to anyone else's.
--   saaty_leaderboard read for every signed-in user (`using (true)`, select
--                     only, deliberate: the weekly league is public to the
--                     app's users), and insert, update and delete only your
--                     own row. The delete policy is not optional: the account
--                     reset in CloudSyncService.deleteAllForUser deletes the
--                     league row, and with no delete policy RLS hides that row
--                     from the DELETE, which still answers 204 while the row
--                     survives - a silent failure, not an error.
--   saaty_focus_rooms read for every signed-in user (a room is joinable by
--                     code, so its row has to be readable), and insert, update
--                     and delete only where `owner_id` is you.
--   saaty_room_members read for every signed-in user (the member list of a
--                     room you joined), and insert, update and delete only your
--                     own row.
--
-- Idempotent and safe to run twice. It creates no tables and no columns: this
-- is a policy fix, not a schema migration.

begin;

do $$
declare
  p record;
  r record;
begin
  -- 1. Drop every policy on the Saaty tables, by name, whatever created it.
  for p in
    select schemaname, tablename, policyname
      from pg_policies
     where schemaname = 'public'
       and tablename in (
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
         'saaty_room_members'
       )
  loop
    execute format(
      'drop policy if exists %I on %I.%I',
      p.policyname, p.schemaname, p.tablename
    );
  end loop;

  -- 2. Recreate the intended set, skipping any table or column this project
  --    does not have.
  for r in
    select * from (values
      ('saaty_entries',            'user_id',  'saaty_entries_owner',            'all',
       'user_id = ((select auth.jwt()) ->> ''sub'')', 'user_id = ((select auth.jwt()) ->> ''sub'')'),
      ('saaty_goals',              'user_id',  'saaty_goals_owner',              'all',
       'user_id = ((select auth.jwt()) ->> ''sub'')', 'user_id = ((select auth.jwt()) ->> ''sub'')'),
      ('saaty_health_logs',        'user_id',  'saaty_health_logs_owner',        'all',
       'user_id = ((select auth.jwt()) ->> ''sub'')', 'user_id = ((select auth.jwt()) ->> ''sub'')'),
      ('saaty_pomodoro_sessions',  'user_id',  'saaty_pomodoro_sessions_owner',  'all',
       'user_id = ((select auth.jwt()) ->> ''sub'')', 'user_id = ((select auth.jwt()) ->> ''sub'')'),
      ('saaty_user_prefs',         'user_id',  'saaty_user_prefs_owner',         'all',
       'user_id = ((select auth.jwt()) ->> ''sub'')', 'user_id = ((select auth.jwt()) ->> ''sub'')'),
      ('saaty_countdowns',         'user_id',  'saaty_countdowns_owner',         'all',
       'user_id = ((select auth.jwt()) ->> ''sub'')', 'user_id = ((select auth.jwt()) ->> ''sub'')'),
      ('saaty_habits',             'user_id',  'saaty_habits_owner',             'all',
       'user_id = ((select auth.jwt()) ->> ''sub'')', 'user_id = ((select auth.jwt()) ->> ''sub'')'),
      ('saaty_habit_checkins',     'user_id',  'saaty_habit_checkins_owner',     'all',
       'user_id = ((select auth.jwt()) ->> ''sub'')', 'user_id = ((select auth.jwt()) ->> ''sub'')'),
      ('saaty_leaderboard',        'user_id',  'saaty_leaderboard_read',         'select',
       'true', null),
      ('saaty_leaderboard',        'user_id',  'saaty_leaderboard_insert',       'insert',
       null, 'user_id = ((select auth.jwt()) ->> ''sub'')'),
      ('saaty_leaderboard',        'user_id',  'saaty_leaderboard_update',       'update',
       'user_id = ((select auth.jwt()) ->> ''sub'')', 'user_id = ((select auth.jwt()) ->> ''sub'')'),
      ('saaty_leaderboard',        'user_id',  'saaty_leaderboard_delete',       'delete',
       'user_id = ((select auth.jwt()) ->> ''sub'')', null),
      ('saaty_focus_rooms',        'owner_id', 'saaty_focus_rooms_read',         'select',
       'true', null),
      ('saaty_focus_rooms',        'owner_id', 'saaty_focus_rooms_insert',       'insert',
       null, 'owner_id = ((select auth.jwt()) ->> ''sub'')'),
      ('saaty_focus_rooms',        'owner_id', 'saaty_focus_rooms_update',       'update',
       'owner_id = ((select auth.jwt()) ->> ''sub'')', 'owner_id = ((select auth.jwt()) ->> ''sub'')'),
      ('saaty_focus_rooms',        'owner_id', 'saaty_focus_rooms_delete',       'delete',
       'owner_id = ((select auth.jwt()) ->> ''sub'')', null),
      ('saaty_room_members',       'user_id',  'saaty_room_members_read',        'select',
       'true', null),
      ('saaty_room_members',       'user_id',  'saaty_room_members_insert',      'insert',
       null, 'user_id = ((select auth.jwt()) ->> ''sub'')'),
      ('saaty_room_members',       'user_id',  'saaty_room_members_update',      'update',
       'user_id = ((select auth.jwt()) ->> ''sub'')', 'user_id = ((select auth.jwt()) ->> ''sub'')'),
      ('saaty_room_members',       'user_id',  'saaty_room_members_delete',      'delete',
       'user_id = ((select auth.jwt()) ->> ''sub'')', null)
    ) as t(tbl, owner_col, pol, cmd, usg, chk)
  loop
    if to_regclass('public.' || r.tbl) is null then
      raise notice 'skipped %: the table does not exist on this project', r.tbl;
      continue;
    end if;
    if not exists (
      select 1 from information_schema.columns
       where table_schema = 'public'
         and table_name = r.tbl
         and column_name = r.owner_col
    ) then
      raise notice 'skipped %: column % does not exist', r.tbl, r.owner_col;
      continue;
    end if;

    if r.usg is null then
      execute format(
        'create policy %I on public.%I for %s to authenticated with check (%s)',
        r.pol, r.tbl, r.cmd, r.chk
      );
    elsif r.chk is null then
      execute format(
        'create policy %I on public.%I for %s to authenticated using (%s)',
        r.pol, r.tbl, r.cmd, r.usg
      );
    else
      execute format(
        'create policy %I on public.%I for %s to authenticated using (%s) with check (%s)',
        r.pol, r.tbl, r.cmd, r.usg, r.chk
      );
    end if;
  end loop;
end $$;

commit;
