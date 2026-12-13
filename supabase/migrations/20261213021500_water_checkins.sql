-- ════════════════════════════════════════════════════════════════════
-- On-water safety check-in / check-out for Skipper, Crew, and RC.
-- Tracks who is currently on the water vs safely back ashore each day.
-- ════════════════════════════════════════════════════════════════════

create table public.water_checkins (
  id              uuid primary key default gen_random_uuid(),
  club_id         uuid not null references public.clubs(id) on delete cascade,
  event_id        uuid references public.race_events(id) on delete set null,
  user_id         uuid not null references auth.users(id) on delete cascade,
  member_name     text not null default '',
  boat_name       text not null default '',
  sail_number     text not null default '',
  role            text not null check (role in ('skipper', 'crew', 'rc')),
  session_date    date not null default current_date,
  status          text not null default 'on_water' check (status in ('on_water', 'off_water')),
  checked_in_at   timestamptz not null default now(),
  checked_out_at  timestamptz,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  unique (club_id, user_id, session_date)
);

create index water_checkins_club_date_idx
  on public.water_checkins (club_id, session_date, checked_in_at);
create index water_checkins_user_idx
  on public.water_checkins (user_id);

create trigger water_checkins_updated_at
  before update on public.water_checkins
  for each row execute function private.set_updated_at();

alter table public.water_checkins enable row level security;

-- All club members can see who is on/off the water for safety.
create policy water_checkins_select on public.water_checkins
  for select to authenticated
  using (private.is_club_member(club_id));

-- Members check themselves in/out.
create policy water_checkins_insert on public.water_checkins
  for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and private.is_club_member(club_id)
  );

-- Members update their own status; RC can also mark someone ashore.
create policy water_checkins_update on public.water_checkins
  for update to authenticated
  using (
    (user_id = (select auth.uid()) and private.is_club_member(club_id))
    or private.is_rc(club_id)
  )
  with check (
    (user_id = (select auth.uid()) and private.is_club_member(club_id))
    or private.is_rc(club_id)
  );

create policy water_checkins_delete on public.water_checkins
  for delete to authenticated
  using (private.is_rc(club_id));

-- Expose live updates via Supabase Realtime.
alter publication supabase_realtime add table public.water_checkins;
