-- A mood is optional, and so is sleep (#48, PR 2 of 2).
--
-- Both columns were NOT NULL with a default, which is what let an entry the
-- user never rated read as a 3/4 focus day and a night they never logged read
-- as seven hours. The client now sends null and treats it as "not logged".
--
-- `source` and `observed_at` travel with the entry: source tells a real user
-- choice apart from a legacy default, observed_at records when the work
-- actually happened instead of the slot start the UI clamped it into.

alter table public.saaty_entries alter column mood drop not null;
alter table public.saaty_entries alter column mood drop default;

alter table public.saaty_entries
  add column if not exists source text not null default 'legacy';
alter table public.saaty_entries
  add column if not exists observed_at bigint;

-- Existing rows were written by a client that always filled mood in, so they
-- are marked legacy rather than assumed honest.
update public.saaty_entries set source = 'legacy' where source is null;

alter table public.saaty_health_logs
  alter column sleep_hours drop not null;
alter table public.saaty_health_logs
  alter column sleep_hours drop default;
