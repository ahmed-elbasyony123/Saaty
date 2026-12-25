-- Passive focus telemetry on Pomodoro sessions (#92).
--
-- Every column is nullable with no default, which is the same rule the local
-- SQLite schema keeps: a row that predates this migration reads back NULL on
-- every device, because nothing measured it. A default of 0 here would
-- manufacture a measurement nobody took, and the whole dataset rests on being
-- able to tell "measured zero" from "not measured".
--
-- Apply this BEFORE a client that writes these columns ships. The push sends
-- every key from `toDbMap()`, and PostgREST rejects an insert that names a
-- column the table does not have, so a client that ships first does not lose a
-- field, it fails every Pomodoro push. The other direction is safe: an older
-- client omits the keys and every one of them is nullable.
--
-- Re-runnable, in this file's style.

alter table public.saaty_pomodoro_sessions
  add column if not exists pause_count integer,
  add column if not exists total_pause_sec integer,
  add column if not exists away_count integer,
  add column if not exists away_sec integer,
  add column if not exists ended_reason text,
  add column if not exists break_skipped integer,
  add column if not exists local_hour integer,
  add column if not exists day_of_week integer,
  add column if not exists energy_rating integer,
  add column if not exists telemetry_source text,
  add column if not exists suggested_minutes integer,
  add column if not exists longest_focus_sec integer,
  add column if not exists time_to_first_pause_sec integer,
  add column if not exists sessions_today_before integer,
  add column if not exists focus_minutes_today_before integer,
  add column if not exists utc_offset_min integer,
  add column if not exists telemetry_version integer,
  add column if not exists unfocused_sec integer,
  add column if not exists platform text;

-- Range guards. A CHECK cannot tell a real zero from a manufactured one, so
-- these only cover domains that are actually closed.
alter table public.saaty_pomodoro_sessions
  drop constraint if exists saaty_pomodoro_local_hour_range,
  drop constraint if exists saaty_pomodoro_day_of_week_range,
  drop constraint if exists saaty_pomodoro_ended_reason_domain,
  drop constraint if exists saaty_pomodoro_energy_rating_range,
  drop constraint if exists saaty_pomodoro_telemetry_source_domain,
  drop constraint if exists saaty_pomodoro_utc_offset_range,
  drop constraint if exists saaty_pomodoro_platform_domain;

alter table public.saaty_pomodoro_sessions
  add constraint saaty_pomodoro_local_hour_range
    check (local_hour is null or local_hour between 0 and 23),
  add constraint saaty_pomodoro_day_of_week_range
    check (day_of_week is null or day_of_week between 1 and 7),
  add constraint saaty_pomodoro_ended_reason_domain
    check (
      ended_reason is null
      or ended_reason in ('completed', 'cancelled', 'abandoned', 'manual')
    ),
  -- 1-4, the same scale the mood emoji already scores focus on, so one scale
  -- serves the whole dataset.
  add constraint saaty_pomodoro_energy_rating_range
    check (energy_rating is null or energy_rating between 1 and 4),
  add constraint saaty_pomodoro_telemetry_source_domain
    check (
      telemetry_source is null
      or telemetry_source in ('live', 'manual', 'legacy')
    ),
  add constraint saaty_pomodoro_utc_offset_range
    check (utc_offset_min is null or utc_offset_min between -840 and 840),
  add constraint saaty_pomodoro_platform_domain
    check (
      platform is null
      or platform in ('android', 'windows', 'ios', 'macos', 'linux')
    );

-- The one backfill, and it records an absence rather than inventing a value:
-- rows that already exist were not observed under this definition.
update public.saaty_pomodoro_sessions
   set telemetry_source = case when is_manual then 'manual' else 'legacy' end
 where telemetry_source is null;

-- No new RLS policy or grant: the existing table-level policy and grants cover
-- new columns.
