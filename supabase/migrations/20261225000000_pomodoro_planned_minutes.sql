-- A session says how long it was planned for (#98, from the #92 schema plan).
--
-- `duration_minutes` keeps meaning the time actually spent, which is what
-- overtime makes it stop being a constant. Nullable and with no default, so a
-- row that predates this migration reads back NULL rather than a length it
-- never had.
--
-- #92's `20261225000000_pomodoro_telemetry.sql` adds the same column with
-- `if not exists`; whichever of the two lands second is a no-op here.
--
-- Apply this before a client that sends the key ships: the push names every
-- key from `toDbMap()`, and PostgREST rejects an insert naming a column the
-- table does not have.

alter table public.saaty_pomodoro_sessions
  add column if not exists planned_minutes integer;
