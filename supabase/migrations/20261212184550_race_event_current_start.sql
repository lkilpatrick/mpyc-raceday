-- The RC flow records which race_starts row the running race uses.
alter table public.race_events
  add column if not exists race_start_id uuid references public.race_starts(id) on delete set null;
create index if not exists race_events_race_start_idx on public.race_events (race_start_id);
