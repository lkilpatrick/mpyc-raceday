-- ════════════════════════════════════════════════════════════════════
-- GPS tracking.
--
-- Per-tick live positions do NOT go through the database: phones send
-- them over a Realtime Broadcast channel per race (Phase 4). The
-- database keeps:
--   live_positions  one latest row per boat per event (upserted every
--                   10-15 s with each batch) so late joiners can draw
--                   the fleet immediately;
--   track_points    batched GPS points for replay;
--   race_tracks     one summary row per boat per event.
-- ════════════════════════════════════════════════════════════════════

create table public.live_positions (
  club_id       uuid not null references public.clubs(id) on delete cascade,
  event_id      uuid not null references public.race_events(id) on delete cascade,
  boat_key      text not null,              -- boat id or sail number
  boat_id       uuid references public.boats(id) on delete set null,
  user_id       uuid references auth.users(id) on delete set null,
  sail_number   text not null default '',
  boat_name     text not null default '',
  lat           double precision not null,
  lon           double precision not null,
  speed_kts     real,
  heading       real,
  accuracy_m    real,
  source        text not null default 'phone',
  status        text not null default 'racing',
  point_count   integer not null default 0,
  finished_at   timestamptz,
  updated_at    timestamptz not null default now(),
  primary key (event_id, boat_key)
);
create index live_positions_club_idx on public.live_positions (club_id);
create index live_positions_boat_idx on public.live_positions (boat_id);
create index live_positions_user_idx on public.live_positions (user_id);

create table public.track_points (
  id           bigint generated always as identity primary key,
  club_id      uuid not null references public.clubs(id) on delete cascade,
  event_id     uuid not null references public.race_events(id) on delete cascade,
  boat_key     text not null,
  user_id      uuid references auth.users(id) on delete set null,
  recorded_at  timestamptz not null,
  lat          double precision not null,
  lon          double precision not null,
  speed_kts    real,
  heading      real,
  accuracy_m   real
);
create index track_points_event_boat_time_idx on public.track_points (event_id, boat_key, recorded_at);
create index track_points_club_idx on public.track_points (club_id);
create index track_points_user_idx on public.track_points (user_id);

create table public.race_tracks (
  id            uuid primary key default gen_random_uuid(),
  club_id       uuid not null references public.clubs(id) on delete cascade,
  event_id      uuid not null references public.race_events(id) on delete cascade,
  boat_key      text not null,
  user_id       uuid references auth.users(id) on delete set null,
  course_id     uuid references public.courses(id) on delete set null,
  boat_name     text,
  sail_number   text,
  boat_class    text,
  started_at    timestamptz,
  finished_at   timestamptz,
  distance_nm   numeric(8,2),
  max_speed_kts real,
  avg_speed_kts real,
  point_count   integer not null default 0,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (event_id, boat_key)
);
create index race_tracks_user_idx on public.race_tracks (user_id);
create index race_tracks_course_idx on public.race_tracks (course_id);
create index race_tracks_club_idx on public.race_tracks (club_id);
create trigger race_tracks_updated_at before update on public.race_tracks
  for each row execute function private.set_updated_at();

alter table public.live_positions enable row level security;
alter table public.track_points   enable row level security;
alter table public.race_tracks    enable row level security;

-- Any club member may read; any club member may write their own
-- position/points (user_id must be them). RC may correct or delete.
create policy live_positions_select on public.live_positions for select to authenticated
  using (private.is_club_member(club_id));
create policy live_positions_insert on public.live_positions for insert to authenticated
  with check (private.is_club_member(club_id) and (user_id = (select auth.uid()) or private.is_rc(club_id)));
create policy live_positions_update on public.live_positions for update to authenticated
  using (user_id = (select auth.uid()) or private.is_rc(club_id))
  with check (private.is_club_member(club_id) and (user_id = (select auth.uid()) or private.is_rc(club_id)));
create policy live_positions_delete on public.live_positions for delete to authenticated
  using (private.is_rc(club_id));

create policy track_points_select on public.track_points for select to authenticated
  using (private.is_club_member(club_id));
create policy track_points_insert on public.track_points for insert to authenticated
  with check (private.is_club_member(club_id) and user_id = (select auth.uid()));
create policy track_points_delete on public.track_points for delete to authenticated
  using (private.is_rc(club_id) or user_id = (select auth.uid()));

create policy race_tracks_select on public.race_tracks for select to authenticated
  using (private.is_club_member(club_id));
create policy race_tracks_insert on public.race_tracks for insert to authenticated
  with check (private.is_club_member(club_id) and user_id = (select auth.uid()));
create policy race_tracks_update on public.race_tracks for update to authenticated
  using (private.is_rc(club_id) or user_id = (select auth.uid()))
  with check (private.is_club_member(club_id) and (private.is_rc(club_id) or user_id = (select auth.uid())));
create policy race_tracks_delete on public.race_tracks for delete to authenticated
  using (private.is_rc(club_id) or user_id = (select auth.uid()));
