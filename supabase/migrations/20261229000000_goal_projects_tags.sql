-- Add optional project grouping and free-form tags to goals.
alter table public.saaty_goals
  add column if not exists project text,
  add column if not exists tags jsonb not null default '[]'::jsonb;
