-- ════════════════════════════════════════════════════════════════════
-- Course data (marks, distances, wind groups, courses), fleets, boats
-- and handicap ratings. Codes ("X", "LV", "santana22", "S_SW") are
-- unique per club so imports and the app can refer to them stably.
-- ════════════════════════════════════════════════════════════════════

create table public.fleets (
  id           uuid primary key default gen_random_uuid(),
  club_id      uuid not null references public.clubs(id) on delete cascade,
  code         text not null,
  name         text not null,
  type         text not null default 'one_design' check (type in ('one_design', 'handicap')),
  description  text not null default '',
  sort_order   integer not null default 0,
  is_active    boolean not null default true,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (club_id, code)
);

create table public.wind_groups (
  id           uuid primary key default gen_random_uuid(),
  club_id      uuid not null references public.clubs(id) on delete cascade,
  code         text not null,
  label        text not null,
  wind_from    smallint not null check (wind_from between 0 and 360),
  wind_to      smallint not null check (wind_to between 0 and 360),
  color        text not null default '#2563EB',
  bg_color     text not null default '#EFF6FF',
  sort_order   integer not null default 0,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (club_id, code)
);

create table public.marks (
  id           uuid primary key default gen_random_uuid(),
  club_id      uuid not null references public.clubs(id) on delete cascade,
  code         text not null,
  name         text not null,
  type         text not null default 'permanent'
               check (type in ('permanent', 'temporary', 'government', 'harbor', 'inflatable')),
  latitude     double precision check (latitude between -90 and 90),
  longitude    double precision check (longitude between -180 and 180),
  description  text,
  is_active    boolean not null default true,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  unique (club_id, code)
);

create table public.mark_distances (
  id                 uuid primary key default gen_random_uuid(),
  club_id            uuid not null references public.clubs(id) on delete cascade,
  from_mark_id       uuid not null references public.marks(id) on delete cascade,
  to_mark_id         uuid not null references public.marks(id) on delete cascade,
  distance_nm        numeric(6,2) not null check (distance_nm >= 0),
  heading_magnetic   numeric(5,1) not null check (heading_magnetic between 0 and 360),
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  unique (from_mark_id, to_mark_id),
  check (from_mark_id <> to_mark_id)
);
create index mark_distances_club_idx on public.mark_distances (club_id);
create index mark_distances_to_idx on public.mark_distances (to_mark_id);

-- sequence: ordered legs, e.g.
--   [{"order":1,"markCode":"1","rounding":"port","isStart":true,"isFinish":false}, ...]
-- Kept as jsonb (the plan's "flexible bits" rule); mark codes resolve
-- against public.marks for the same club.
create table public.courses (
  id                   uuid primary key default gen_random_uuid(),
  club_id              uuid not null references public.clubs(id) on delete cascade,
  course_number        text not null,
  name                 text not null,
  wind_group_id        uuid references public.wind_groups(id) on delete set null,
  wind_dir_min         smallint check (wind_dir_min between 0 and 360),
  wind_dir_max         smallint check (wind_dir_max between 0 and 360),
  distance_nm          numeric(6,2) not null default 0,
  sequence             jsonb not null default '[]'::jsonb check (jsonb_typeof(sequence) = 'array'),
  finish_type          text not null default 'committee_boat' check (finish_type in ('committee_boat', 'club_mark')),
  finish_mark_id       uuid references public.marks(id) on delete set null,
  can_multiply         boolean not null default false,
  requires_inflatable  boolean not null default false,
  inflatable_type      text,
  is_active            boolean not null default true,
  notes                text not null default '',
  sort_order           integer not null default 0,
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now(),
  unique (club_id, course_number),
  check (finish_type = 'committee_boat' or finish_mark_id is not null)
);
create index courses_wind_group_idx on public.courses (wind_group_id);
create index courses_finish_mark_idx on public.courses (finish_mark_id);

create table public.boats (
  id               uuid primary key default gen_random_uuid(),
  club_id          uuid not null references public.clubs(id) on delete cascade,
  sail_number      text not null,
  boat_name        text not null default '',
  owner_name       text not null default '',
  owner_member_id  uuid references public.members(id) on delete set null,
  boat_class       text not null default '',
  fleet_id         uuid references public.fleets(id) on delete set null,
  phrf_rating      integer,
  phone            text,
  email            text,
  is_active        boolean not null default true,
  is_rc_fleet      boolean not null default false,
  race_count       integer not null default 0,
  last_raced_at    timestamptz,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now(),
  unique (club_id, sail_number)
);
create index boats_owner_idx on public.boats (owner_member_id);
create index boats_fleet_idx on public.boats (fleet_id);

create table public.handicap_ratings (
  id            uuid primary key default gen_random_uuid(),
  club_id       uuid not null references public.clubs(id) on delete cascade,
  boat_id       uuid references public.boats(id) on delete cascade,
  sail_number   text not null,
  system        text not null default 'PHRF',
  rating        integer not null,
  boat_class    text not null default '',
  valid_from    date,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  unique (club_id, system, sail_number)
);
create index handicap_ratings_boat_idx on public.handicap_ratings (boat_id);

do $$
declare t text;
begin
  foreach t in array array['fleets','wind_groups','marks','mark_distances','courses','boats','handicap_ratings'] loop
    execute format('create trigger %I before update on public.%I for each row execute function private.set_updated_at()', t || '_updated_at', t);
    execute format('alter table public.%I enable row level security', t);
    execute format('create policy %I on public.%I for select to authenticated using (private.is_club_member(club_id))', t || '_select', t);
  end loop;
end $$;

-- Course data: RC chair / web admin write (matches old isRCChair()).
create policy fleets_write on public.fleets for all to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));
create policy wind_groups_write on public.wind_groups for all to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));
create policy marks_write on public.marks for all to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));
create policy mark_distances_write on public.mark_distances for all to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));
create policy courses_write on public.courses for all to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));

-- Boats: RC, admin and skippers maintain the fleet list.
create policy boats_write on public.boats for all to authenticated
  using (private.is_rc_or_skipper(club_id)) with check (private.is_rc_or_skipper(club_id));

-- Handicap ratings: web admin only.
create policy handicap_ratings_write on public.handicap_ratings for all to authenticated
  using (private.is_web_admin(club_id)) with check (private.is_web_admin(club_id));
