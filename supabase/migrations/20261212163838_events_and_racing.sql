-- ════════════════════════════════════════════════════════════════════
-- Season calendar, race events (calendar entry + race-day session
-- state), crew, starts, check-ins, finishes, broadcasts.
-- ════════════════════════════════════════════════════════════════════

create type public.event_status as enum ('scheduled', 'active', 'completed', 'cancelled');
create type public.race_session_status as enum (
  'setup', 'checkin_open', 'start_pending', 'running', 'scoring', 'review', 'finalized', 'abandoned'
);
create type public.crew_role as enum (
  'pro', 'assistant_pro', 'signal_boat', 'mark_boat', 'finish_boat', 'safety_boat', 'other'
);
create type public.confirmation_status as enum ('pending', 'confirmed', 'declined');
-- Same values, same order as ScoreCode in packages/raceday_domain (race engine).
create type public.score_code as enum (
  'finished', 'dnc', 'dns', 'ocs', 'zfp', 'ufd', 'bfd', 'scp', 'nsc', 'dnf', 'ret', 'dsq', 'dne', 'rdg', 'dpi', 'raf'
);

create table public.season_series (
  id           uuid primary key default gen_random_uuid(),
  club_id      uuid not null references public.clubs(id) on delete cascade,
  code         text not null,
  name         text not null,
  start_date   date,
  end_date     date,
  day_of_week  smallint check (day_of_week between 1 and 7),
  color        text not null default '#2563EB',
  is_active    boolean not null default true,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (club_id, code)
);

create table public.race_events (
  id                  uuid primary key default gen_random_uuid(),
  club_id             uuid not null references public.clubs(id) on delete cascade,
  series_id           uuid references public.season_series(id) on delete set null,
  name                text not null,
  event_date          date not null,
  start_time          time,                       -- local, in the club's timezone
  status              public.event_status not null default 'scheduled',
  description         text not null default '',
  location            text not null default '',
  contact             text not null default '',
  extra_info          text not null default '',
  rc_fleet            text not null default '',
  race_committee      text not null default '',
  notes               text,
  vhf_channel         text,
  sunset_at           timestamptz,
  -- race-day session (RC flow)
  session_status      public.race_session_status not null default 'setup',
  course_id           uuid references public.courses(id) on delete set null,
  course_selected_at  timestamptz,
  fleet_courses       jsonb not null default '{}'::jsonb,  -- {"<fleet code>": {"courseId": "...", "multiplier": 1}}
  race_number         integer not null default 1,
  fleet_class         text,
  started_at          timestamptz,
  start_method        text check (start_method in ('horn', 'manual')),
  checkins_closed     boolean not null default false,
  abandoned_at        timestamptz,
  abandoned_reason    text,
  finalized_at        timestamptz,
  clubspot_ready      boolean not null default false,
  finish_lat          double precision,
  finish_lon          double precision,
  finish_zone_radius_m integer,
  is_demo             boolean not null default false,
  created_by          uuid references auth.users(id) on delete set null,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now()
);
create index race_events_club_date_idx on public.race_events (club_id, event_date);
create index race_events_series_idx on public.race_events (series_id);
create index race_events_course_idx on public.race_events (course_id);

-- RC duty roster for an event (was race_events.crewSlots[]).
create table public.event_crew_slots (
  id              uuid primary key default gen_random_uuid(),
  club_id         uuid not null references public.clubs(id) on delete cascade,
  event_id        uuid not null references public.race_events(id) on delete cascade,
  role            public.crew_role not null,
  member_id       uuid references public.members(id) on delete set null,
  member_name     text,
  status          public.confirmation_status not null default 'pending',
  confirmed_at    timestamptz,
  decline_reason  text,
  sort_order      integer not null default 0,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);
create index event_crew_slots_event_idx on public.event_crew_slots (event_id, sort_order);
create index event_crew_slots_member_idx on public.event_crew_slots (member_id);
create index event_crew_slots_club_idx on public.event_crew_slots (club_id);

-- Boat crew for a race (skipper assigns crew; was crew_assignments).
create table public.boat_crew_assignments (
  id            uuid primary key default gen_random_uuid(),
  club_id       uuid not null references public.clubs(id) on delete cascade,
  event_id      uuid references public.race_events(id) on delete cascade,
  boat_id       uuid references public.boats(id) on delete cascade,
  crew_user_id  uuid references auth.users(id) on delete set null,
  member_id     uuid references public.members(id) on delete set null,
  member_name   text not null default '',
  role          text not null default 'crew',
  status        public.confirmation_status not null default 'pending',
  assigned_by   uuid references auth.users(id) on delete set null,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create index boat_crew_assignments_event_idx on public.boat_crew_assignments (event_id);
create index boat_crew_assignments_boat_idx on public.boat_crew_assignments (boat_id);
create index boat_crew_assignments_crew_idx on public.boat_crew_assignments (crew_user_id);
create index boat_crew_assignments_member_idx on public.boat_crew_assignments (member_id);
create index boat_crew_assignments_club_idx on public.boat_crew_assignments (club_id);
create index boat_crew_assignments_assigned_by_idx on public.boat_crew_assignments (assigned_by);

create table public.race_starts (
  id                 uuid primary key default gen_random_uuid(),
  club_id            uuid not null references public.clubs(id) on delete cascade,
  event_id           uuid not null references public.race_events(id) on delete cascade,
  race_number        integer not null default 1,
  fleet_id           uuid references public.fleets(id) on delete set null,
  class_name         text not null default '',
  warning_signal_at  timestamptz,
  prep_signal_at     timestamptz,
  start_at           timestamptz,
  is_general_recall  boolean not null default false,
  is_postponed       boolean not null default false,
  notes              text not null default '',
  is_demo            boolean not null default false,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);
create index race_starts_event_idx on public.race_starts (event_id, race_number);
create index race_starts_fleet_idx on public.race_starts (fleet_id);
create index race_starts_club_idx on public.race_starts (club_id);

create table public.boat_checkins (
  id                         uuid primary key default gen_random_uuid(),
  club_id                    uuid not null references public.clubs(id) on delete cascade,
  event_id                   uuid not null references public.race_events(id) on delete cascade,
  boat_id                    uuid references public.boats(id) on delete set null,
  skipper_member_id          uuid references public.members(id) on delete set null,
  skipper_user_id            uuid references auth.users(id) on delete set null,
  sail_number                text not null,
  boat_name                  text not null default '',
  skipper_name               text not null default '',
  boat_class                 text not null default '',
  phrf_rating                integer,
  checked_in_at              timestamptz not null default now(),
  checked_in_by              uuid references auth.users(id) on delete set null,
  checkin_method             text not null default 'rc' check (checkin_method in ('rc', 'self', 'auto')),
  crew_count                 integer not null default 1,
  crew_names                 text[] not null default '{}',
  souls_on_board             integer,
  safety_equipment_verified  boolean not null default false,
  status                     text not null default 'checked_in'
                             check (status in ('checked_in', 'racing', 'finished', 'dnf', 'withdrawn')),
  lat                        double precision,
  lon                        double precision,
  finished_at                timestamptz,
  notes                      text not null default '',
  is_demo                    boolean not null default false,
  created_at                 timestamptz not null default now(),
  updated_at                 timestamptz not null default now(),
  unique (event_id, sail_number)
);
create index boat_checkins_boat_idx on public.boat_checkins (boat_id);
create index boat_checkins_skipper_member_idx on public.boat_checkins (skipper_member_id);
create index boat_checkins_skipper_user_idx on public.boat_checkins (skipper_user_id);
create index boat_checkins_checked_in_by_idx on public.boat_checkins (checked_in_by);
create index boat_checkins_club_idx on public.boat_checkins (club_id);

create table public.finish_records (
  id                 uuid primary key default gen_random_uuid(),
  club_id            uuid not null references public.clubs(id) on delete cascade,
  event_id           uuid not null references public.race_events(id) on delete cascade,
  race_start_id      uuid references public.race_starts(id) on delete cascade,
  boat_checkin_id    uuid references public.boat_checkins(id) on delete set null,
  boat_id            uuid references public.boats(id) on delete set null,
  sail_number        text not null,
  boat_name          text not null default '',
  finished_at        timestamptz,
  elapsed_seconds    numeric(10,2),
  corrected_seconds  numeric(10,2),
  score_code         public.score_code not null default 'finished',
  position           integer,
  adjustment_note    text,
  recorded_by        uuid references auth.users(id) on delete set null,
  is_demo            boolean not null default false,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);
create index finish_records_event_idx on public.finish_records (event_id, position);
create index finish_records_start_idx on public.finish_records (race_start_id);
create index finish_records_checkin_idx on public.finish_records (boat_checkin_id);
create index finish_records_boat_idx on public.finish_records (boat_id);
create index finish_records_recorded_by_idx on public.finish_records (recorded_by);
create index finish_records_club_idx on public.finish_records (club_id);

create type public.broadcast_target as enum ('everyone', 'skippers_only', 'onshore');

create table public.fleet_broadcasts (
  id              uuid primary key default gen_random_uuid(),
  club_id         uuid not null references public.clubs(id) on delete cascade,
  event_id        uuid references public.race_events(id) on delete cascade,
  sent_by         uuid references auth.users(id) on delete set null,
  sent_by_name    text not null default '',
  type            text not null default 'general',
  message         text not null,
  target          public.broadcast_target not null default 'everyone',
  requires_ack    boolean not null default false,
  delivery_count  integer not null default 0,
  is_demo         boolean not null default false,
  sent_at         timestamptz not null default now()
);
create index fleet_broadcasts_event_idx on public.fleet_broadcasts (event_id, sent_at desc);
create index fleet_broadcasts_club_idx on public.fleet_broadcasts (club_id, sent_at desc);
create index fleet_broadcasts_sent_by_idx on public.fleet_broadcasts (sent_by);

create table public.broadcast_acks (
  broadcast_id  uuid not null references public.fleet_broadcasts(id) on delete cascade,
  user_id       uuid not null references auth.users(id) on delete cascade,
  club_id       uuid not null references public.clubs(id) on delete cascade,
  acked_at      timestamptz not null default now(),
  primary key (broadcast_id, user_id)
);
create index broadcast_acks_user_idx on public.broadcast_acks (user_id);
create index broadcast_acks_club_idx on public.broadcast_acks (club_id);

create table public.fleet_notifications (
  id           uuid primary key default gen_random_uuid(),
  club_id      uuid not null references public.clubs(id) on delete cascade,
  event_id     uuid references public.race_events(id) on delete cascade,
  type         text not null,
  boat_id      uuid references public.boats(id) on delete set null,
  sail_number  text,
  boat_name    text,
  user_id      uuid references auth.users(id) on delete set null,
  message      text not null default '',
  read_at      timestamptz,
  created_at   timestamptz not null default now()
);
create index fleet_notifications_event_idx on public.fleet_notifications (event_id, created_at desc);
create index fleet_notifications_boat_idx on public.fleet_notifications (boat_id);
create index fleet_notifications_user_idx on public.fleet_notifications (user_id);
create index fleet_notifications_club_idx on public.fleet_notifications (club_id);

create table public.crew_signoffs (
  id          uuid primary key default gen_random_uuid(),
  club_id     uuid not null references public.clubs(id) on delete cascade,
  event_id    uuid references public.race_events(id) on delete cascade,
  boat_id     uuid references public.boats(id) on delete set null,
  user_id     uuid not null references auth.users(id) on delete cascade,
  signed_at   timestamptz not null default now()
);
create index crew_signoffs_event_idx on public.crew_signoffs (event_id);
create index crew_signoffs_boat_idx on public.crew_signoffs (boat_id);
create index crew_signoffs_user_idx on public.crew_signoffs (user_id);
create index crew_signoffs_club_idx on public.crew_signoffs (club_id);

-- ── triggers + RLS ───────────────────────────────────────────────────
do $$
declare t text;
begin
  foreach t in array array['season_series','race_events','event_crew_slots','boat_crew_assignments',
                           'race_starts','boat_checkins','finish_records'] loop
    execute format('create trigger %I before update on public.%I for each row execute function private.set_updated_at()', t || '_updated_at', t);
  end loop;
  foreach t in array array['season_series','race_events','event_crew_slots','boat_crew_assignments',
                           'race_starts','boat_checkins','finish_records','fleet_broadcasts',
                           'broadcast_acks','fleet_notifications','crew_signoffs'] loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

-- season_series: members read, RC writes.
create policy season_series_select on public.season_series for select to authenticated
  using (private.is_club_member(club_id));
create policy season_series_write on public.season_series for all to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));

-- race_events: members read; RC/admin/skipper create+update; RC/admin delete.
create policy race_events_select on public.race_events for select to authenticated
  using (private.is_club_member(club_id));
create policy race_events_insert on public.race_events for insert to authenticated
  with check (private.is_rc_or_skipper(club_id));
create policy race_events_update on public.race_events for update to authenticated
  using (private.is_rc_or_skipper(club_id)) with check (private.is_rc_or_skipper(club_id));
create policy race_events_delete on public.race_events for delete to authenticated
  using (private.is_rc(club_id));

-- event_crew_slots: members read; RC manages. The assigned member
-- confirms/declines through respond_to_crew_slot() (below), so they can
-- only change the status fields, never the role or who is assigned.
create policy event_crew_slots_select on public.event_crew_slots for select to authenticated
  using (private.is_club_member(club_id));
create policy event_crew_slots_rc on public.event_crew_slots for all to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));

-- boat_crew_assignments: members read; RC/admin/skipper write. Crew
-- answer through respond_to_boat_crew_assignment().
create policy boat_crew_assignments_select on public.boat_crew_assignments for select to authenticated
  using (private.is_club_member(club_id));
create policy boat_crew_assignments_write on public.boat_crew_assignments for all to authenticated
  using (private.is_rc_or_skipper(club_id)) with check (private.is_rc_or_skipper(club_id));

create or replace function public.respond_to_crew_slot(
  p_slot uuid, p_status public.confirmation_status, p_decline_reason text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.event_crew_slots s
     set status = p_status,
         confirmed_at = case when p_status = 'confirmed' then now() else null end,
         decline_reason = case when p_status = 'declined' then p_decline_reason else null end
   where s.id = p_slot
     and s.member_id in (select m.id from public.members m
                         where m.user_id = (select auth.uid()) and m.club_id = s.club_id);
  if not found then
    raise exception 'slot not found or not assigned to you' using errcode = '42501';
  end if;
end;
$$;
revoke all on function public.respond_to_crew_slot(uuid, public.confirmation_status, text) from public, anon;
grant execute on function public.respond_to_crew_slot(uuid, public.confirmation_status, text) to authenticated;

create or replace function public.respond_to_boat_crew_assignment(
  p_assignment uuid, p_status public.confirmation_status
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.boat_crew_assignments a
     set status = p_status
   where a.id = p_assignment and a.crew_user_id = (select auth.uid());
  if not found then
    raise exception 'assignment not found or not yours' using errcode = '42501';
  end if;
end;
$$;
revoke all on function public.respond_to_boat_crew_assignment(uuid, public.confirmation_status) from public, anon;
grant execute on function public.respond_to_boat_crew_assignment(uuid, public.confirmation_status) to authenticated;

-- race_starts: members read, RC writes.
create policy race_starts_select on public.race_starts for select to authenticated
  using (private.is_club_member(club_id));
create policy race_starts_write on public.race_starts for all to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));

-- boat_checkins: members read; RC/admin/skipper create; RC or the person
-- who checked in may update; RC deletes.
create policy boat_checkins_select on public.boat_checkins for select to authenticated
  using (private.is_club_member(club_id));
create policy boat_checkins_insert on public.boat_checkins for insert to authenticated
  with check (private.is_rc_or_skipper(club_id));
create policy boat_checkins_update on public.boat_checkins for update to authenticated
  using (private.is_rc(club_id) or (checked_in_by = (select auth.uid()) and private.is_club_member(club_id)))
  with check (private.is_rc(club_id) or (checked_in_by = (select auth.uid()) and private.is_club_member(club_id)));
create policy boat_checkins_delete on public.boat_checkins for delete to authenticated
  using (private.is_rc(club_id));

-- finish_records: members read, RC writes.
create policy finish_records_select on public.finish_records for select to authenticated
  using (private.is_club_member(club_id));
create policy finish_records_write on public.finish_records for all to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));

-- fleet_broadcasts: members read, RC creates/deletes.
create policy fleet_broadcasts_select on public.fleet_broadcasts for select to authenticated
  using (private.is_club_member(club_id));
create policy fleet_broadcasts_insert on public.fleet_broadcasts for insert to authenticated
  with check (private.is_rc(club_id));
create policy fleet_broadcasts_update on public.fleet_broadcasts for update to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));
create policy fleet_broadcasts_delete on public.fleet_broadcasts for delete to authenticated
  using (private.is_rc(club_id));

-- broadcast_acks: members read; you ack only as yourself.
create policy broadcast_acks_select on public.broadcast_acks for select to authenticated
  using (private.is_club_member(club_id));
create policy broadcast_acks_insert on public.broadcast_acks for insert to authenticated
  with check (user_id = (select auth.uid()) and private.is_club_member(club_id));
create policy broadcast_acks_update on public.broadcast_acks for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));

-- fleet_notifications: members read, RC writes.
create policy fleet_notifications_select on public.fleet_notifications for select to authenticated
  using (private.is_club_member(club_id));
create policy fleet_notifications_write on public.fleet_notifications for all to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));

-- crew_signoffs: RC reads all, you read your own; you sign off as yourself.
create policy crew_signoffs_select on public.crew_signoffs for select to authenticated
  using (private.is_rc(club_id) or user_id = (select auth.uid()));
create policy crew_signoffs_insert on public.crew_signoffs for insert to authenticated
  with check (user_id = (select auth.uid()) and private.is_club_member(club_id));
