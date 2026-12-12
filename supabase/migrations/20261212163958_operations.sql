-- ════════════════════════════════════════════════════════════════════
-- Incidents/protests, checklists, maintenance, weather, crew chat,
-- per-user profiles, push tokens, audit log, server-side logs.
-- ════════════════════════════════════════════════════════════════════

-- ── Incidents (merges incidents + race_incidents) ────────────────────
create type public.incident_status as enum (
  'reported', 'protest_filed', 'hearing_scheduled', 'hearing_complete', 'resolved', 'withdrawn'
);

create table public.incidents (
  id                  uuid primary key default gen_random_uuid(),
  club_id             uuid not null references public.clubs(id) on delete cascade,
  event_id            uuid references public.race_events(id) on delete set null,
  event_name          text not null default '',
  race_number         integer,
  reported_by         uuid references auth.users(id) on delete set null,
  reported_by_name    text not null default '',
  reported_at         timestamptz not null default now(),
  incident_time       timestamptz,
  description         text not null default '',
  location_on_course  text,
  location_detail     text not null default '',
  course_name         text not null default '',
  rules_alleged       text[] not null default '{}',
  status              public.incident_status not null default 'reported',
  -- {scheduledAt, location, juryMembers[], findingOfFact, rulesBroken[], penalty, decisionNotes}
  hearing             jsonb,
  resolution          text not null default '',
  penalty_applied     text not null default '',
  witnesses           text[] not null default '{}',
  attachments         text[] not null default '{}',   -- storage object paths
  weather_snapshot    jsonb,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now()
);
create index incidents_club_idx on public.incidents (club_id, reported_at desc);
create index incidents_event_idx on public.incidents (event_id);
create index incidents_reported_by_idx on public.incidents (reported_by);

create type public.incident_boat_role as enum ('protesting', 'protested', 'witness');

create table public.incident_boats (
  id            uuid primary key default gen_random_uuid(),
  club_id       uuid not null references public.clubs(id) on delete cascade,
  incident_id   uuid not null references public.incidents(id) on delete cascade,
  boat_id       uuid references public.boats(id) on delete set null,
  sail_number   text not null default '',
  boat_name     text not null default '',
  skipper_name  text not null default '',
  boat_class    text not null default '',
  role          public.incident_boat_role not null
);
create index incident_boats_incident_idx on public.incident_boats (incident_id);
create index incident_boats_boat_idx on public.incident_boats (boat_id);
create index incident_boats_club_idx on public.incident_boats (club_id);

create table public.incident_comments (
  id            uuid primary key default gen_random_uuid(),
  club_id       uuid not null references public.clubs(id) on delete cascade,
  incident_id   uuid not null references public.incidents(id) on delete cascade,
  author_id     uuid references auth.users(id) on delete set null,
  author_name   text not null default '',
  text          text not null,
  created_at    timestamptz not null default now()
);
create index incident_comments_incident_idx on public.incident_comments (incident_id, created_at);
create index incident_comments_author_idx on public.incident_comments (author_id);
create index incident_comments_club_idx on public.incident_comments (club_id);

-- ── Checklists ───────────────────────────────────────────────────────
create type public.checklist_type as enum ('pre_race', 'post_race', 'safety', 'custom');
create type public.checklist_completion_status as enum ('in_progress', 'completed_pending_signoff', 'signed_off');

create table public.checklists (
  id                uuid primary key default gen_random_uuid(),
  club_id           uuid not null references public.clubs(id) on delete cascade,
  name              text not null,
  type              public.checklist_type not null default 'custom',
  -- [{id, title, description, category, requiresPhoto, requiresNote, isCritical, order}]
  items             jsonb not null default '[]'::jsonb check (jsonb_typeof(items) = 'array'),
  version           integer not null default 1,
  is_active         boolean not null default true,
  last_modified_by  uuid references auth.users(id) on delete set null,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);
create index checklists_club_idx on public.checklists (club_id);
create index checklists_modified_by_idx on public.checklists (last_modified_by);

create table public.checklist_completions (
  id             uuid primary key default gen_random_uuid(),
  club_id        uuid not null references public.clubs(id) on delete cascade,
  checklist_id   uuid references public.checklists(id) on delete set null,
  checklist_name text not null default '',
  event_id       uuid references public.race_events(id) on delete set null,
  boat_name      text,
  completed_by   uuid references auth.users(id) on delete set null,
  started_at     timestamptz not null default now(),
  completed_at   timestamptz,
  -- [{itemId, checked, note, photoPath, timestamp}]
  items          jsonb not null default '[]'::jsonb check (jsonb_typeof(items) = 'array'),
  signed_off_by  uuid references auth.users(id) on delete set null,
  signed_off_at  timestamptz,
  status         public.checklist_completion_status not null default 'in_progress',
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);
create index checklist_completions_club_idx on public.checklist_completions (club_id, started_at desc);
create index checklist_completions_checklist_idx on public.checklist_completions (checklist_id);
create index checklist_completions_event_idx on public.checklist_completions (event_id);
create index checklist_completions_completed_by_idx on public.checklist_completions (completed_by);
create index checklist_completions_signed_off_by_idx on public.checklist_completions (signed_off_by);

-- ── Maintenance ──────────────────────────────────────────────────────
create type public.maintenance_priority as enum ('low', 'medium', 'high', 'critical');
create type public.maintenance_status as enum (
  'reported', 'acknowledged', 'in_progress', 'awaiting_parts', 'completed', 'deferred'
);
create type public.maintenance_category as enum (
  'engine', 'electrical', 'hull', 'rigging', 'safety', 'electronics', 'general'
);

create table public.maintenance_requests (
  id                uuid primary key default gen_random_uuid(),
  club_id           uuid not null references public.clubs(id) on delete cascade,
  boat_id           uuid references public.boats(id) on delete set null,
  boat_name         text not null default '',
  title             text not null,
  description       text not null default '',
  priority          public.maintenance_priority not null default 'medium',
  category          public.maintenance_category not null default 'general',
  status            public.maintenance_status not null default 'reported',
  reported_by       uuid references auth.users(id) on delete set null,
  reported_by_name  text not null default '',
  reported_at       timestamptz not null default now(),
  assigned_to       uuid references auth.users(id) on delete set null,
  photos            text[] not null default '{}',     -- storage object paths
  completed_at      timestamptz,
  completion_notes  text,
  estimated_cost    numeric(10,2),
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now()
);
create index maintenance_requests_club_idx on public.maintenance_requests (club_id, reported_at desc);
create index maintenance_requests_boat_idx on public.maintenance_requests (boat_id);
create index maintenance_requests_reported_by_idx on public.maintenance_requests (reported_by);
create index maintenance_requests_assigned_to_idx on public.maintenance_requests (assigned_to);

create table public.maintenance_comments (
  id           uuid primary key default gen_random_uuid(),
  club_id      uuid not null references public.clubs(id) on delete cascade,
  request_id   uuid not null references public.maintenance_requests(id) on delete cascade,
  author_id    uuid references auth.users(id) on delete set null,
  author_name  text not null default '',
  text         text not null,
  photo_path   text,
  created_at   timestamptz not null default now()
);
create index maintenance_comments_request_idx on public.maintenance_comments (request_id, created_at);
create index maintenance_comments_author_idx on public.maintenance_comments (author_id);
create index maintenance_comments_club_idx on public.maintenance_comments (club_id);

create table public.scheduled_maintenance (
  id                 uuid primary key default gen_random_uuid(),
  club_id            uuid not null references public.clubs(id) on delete cascade,
  boat_id            uuid references public.boats(id) on delete set null,
  boat_name          text not null default '',
  title              text not null,
  description        text not null default '',
  interval_days      integer not null check (interval_days > 0),
  last_completed_at  timestamptz,
  next_due_at        timestamptz,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);
create index scheduled_maintenance_club_due_idx on public.scheduled_maintenance (club_id, next_due_at);
create index scheduled_maintenance_boat_idx on public.scheduled_maintenance (boat_id);

-- ── Weather ──────────────────────────────────────────────────────────
-- Latest reading per station (server-written, replaces /weather/*).
create table public.weather_current (
  club_id         uuid not null references public.clubs(id) on delete cascade,
  station_id      text not null,
  station_name    text not null default '',
  station_type    text,
  station_lat     double precision,
  station_lon     double precision,
  is_primary      boolean not null default false,
  dir_deg         smallint,
  speed_kts       real,
  gust_kts        real,
  temp_f          real,
  water_temp_f    real,
  humidity        real,
  pressure_inhg   real,
  text_description text,
  source          text not null default 'unknown',
  error           text,
  raw             jsonb,
  observed_at     timestamptz,
  fetched_at      timestamptz not null default now(),
  primary key (club_id, station_id)
);

-- RC/manual and polled weather log entries (merges weather_logs.entries
-- and weather_entries).
create table public.weather_entries (
  id                    uuid primary key default gen_random_uuid(),
  club_id               uuid not null references public.clubs(id) on delete cascade,
  event_id              uuid references public.race_events(id) on delete cascade,
  observed_at           timestamptz not null default now(),
  source                text not null default 'manual' check (source in ('noaa', 'openweather', 'manual', 'merged', 'station')),
  tag                   text not null default 'routine'
                        check (tag in ('routine', 'pre_race', 'race_start', 'race_finish', 'post_race', 'alert')),
  wind_speed_kts        real,
  wind_gust_kts         real,
  wind_direction_deg    smallint,
  wind_direction_label  text,
  temperature_f         real,
  humidity              real,
  pressure_mb           real,
  visibility            text,
  sea_state             text,
  precipitation         text,
  forecast_summary      text,
  notes                 text not null default '',
  logged_by             uuid references auth.users(id) on delete set null,
  created_at            timestamptz not null default now()
);
create index weather_entries_event_idx on public.weather_entries (event_id, observed_at);
create index weather_entries_club_idx on public.weather_entries (club_id, observed_at desc);
create index weather_entries_logged_by_idx on public.weather_entries (logged_by);

create table public.weather_alerts (
  id          uuid primary key default gen_random_uuid(),
  club_id     uuid not null references public.clubs(id) on delete cascade,
  event_id    uuid references public.race_events(id) on delete cascade,
  type        text not null default 'general',
  message     text not null,
  sent        boolean not null default false,
  created_by  uuid references auth.users(id) on delete set null,
  created_at  timestamptz not null default now()
);
create index weather_alerts_club_idx on public.weather_alerts (club_id, created_at desc);
create index weather_alerts_event_idx on public.weather_alerts (event_id);
create index weather_alerts_created_by_idx on public.weather_alerts (created_by);

-- ── Crew chat (one channel per boat; was crew_chats/{boatId}/messages) ─
create table public.chat_messages (
  id           uuid primary key default gen_random_uuid(),
  club_id      uuid not null references public.clubs(id) on delete cascade,
  boat_id      uuid not null references public.boats(id) on delete cascade,
  author_id    uuid references auth.users(id) on delete set null,
  author_name  text not null default '',
  text         text not null check (length(text) between 1 and 4000),
  created_at   timestamptz not null default now()
);
create index chat_messages_boat_idx on public.chat_messages (boat_id, created_at desc);
create index chat_messages_author_idx on public.chat_messages (author_id);
create index chat_messages_club_idx on public.chat_messages (club_id);

-- ── Per-user app profile (merges crew_profiles + skipper_profiles) ────
create table public.user_profiles (
  club_id        uuid not null references public.clubs(id) on delete cascade,
  user_id        uuid not null references auth.users(id) on delete cascade,
  display_name   text not null default '',
  app_role       text,                       -- 'skipper' | 'crew' | 'spectator' | 'rc'
  boat_id        uuid references public.boats(id) on delete set null,
  boat_label     text,
  sail_number    text,
  boat_position  text,
  updated_at     timestamptz not null default now(),
  primary key (club_id, user_id)
);
create index user_profiles_user_idx on public.user_profiles (user_id);
create index user_profiles_boat_idx on public.user_profiles (boat_id);

-- ── Push tokens (FCM stays for push) ─────────────────────────────────
create table public.push_tokens (
  token       text primary key,
  user_id     uuid not null references auth.users(id) on delete cascade,
  club_id     uuid references public.clubs(id) on delete cascade,
  platform    text check (platform in ('ios', 'android', 'web')),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);
create index push_tokens_user_idx on public.push_tokens (user_id);
create index push_tokens_club_idx on public.push_tokens (club_id);

-- ── Audit log (merges audit_logs + auditLogs) ────────────────────────
create table public.audit_logs (
  id           bigint generated always as identity primary key,
  club_id      uuid not null references public.clubs(id) on delete cascade,
  user_id      uuid references auth.users(id) on delete set null,
  user_name    text not null default '',
  action       text not null,
  category     text,
  entity_type  text,
  entity_id    text,
  details      jsonb not null default '{}'::jsonb,
  source       text not null default 'app',
  created_at   timestamptz not null default now()
);
create index audit_logs_club_idx on public.audit_logs (club_id, created_at desc);
create index audit_logs_user_idx on public.audit_logs (user_id);

-- ── Server-only logs (Edge Functions write with service_role) ────────
-- kind: 'member_sync' | 'clubspot_score' | 'notification' | 'sms' | 'email' | 'admin'
create table public.server_logs (
  id          bigint generated always as identity primary key,
  club_id     uuid references public.clubs(id) on delete cascade,
  kind        text not null,
  status      text not null default 'ok',
  summary     text not null default '',
  details     jsonb not null default '{}'::jsonb,
  created_at  timestamptz not null default now()
);
create index server_logs_club_kind_idx on public.server_logs (club_id, kind, created_at desc);

-- ── triggers + RLS ───────────────────────────────────────────────────
do $$
declare t text;
begin
  foreach t in array array['incidents','checklists','checklist_completions','maintenance_requests',
                           'scheduled_maintenance','user_profiles','push_tokens'] loop
    execute format('create trigger %I before update on public.%I for each row execute function private.set_updated_at()', t || '_updated_at', t);
  end loop;
  foreach t in array array['incidents','incident_boats','incident_comments','checklists','checklist_completions',
                           'maintenance_requests','maintenance_comments','scheduled_maintenance',
                           'weather_current','weather_entries','weather_alerts','chat_messages',
                           'user_profiles','push_tokens','audit_logs','server_logs'] loop
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

-- incidents (+boats, +comments): board/RC/skipper read; RC/admin/skipper
-- create; RC/admin update+delete. Comments: readers may add their own.
create policy incidents_select on public.incidents for select to authenticated
  using (private.has_any_role(club_id, array['web_admin','club_board','rc_chair','skipper']::public.app_role[]));
create policy incidents_insert on public.incidents for insert to authenticated
  with check (private.is_rc_or_skipper(club_id) and reported_by = (select auth.uid()));
create policy incidents_update on public.incidents for update to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));
create policy incidents_delete on public.incidents for delete to authenticated
  using (private.is_rc(club_id));

create policy incident_boats_select on public.incident_boats for select to authenticated
  using (private.has_any_role(club_id, array['web_admin','club_board','rc_chair','skipper']::public.app_role[]));
create policy incident_boats_insert on public.incident_boats for insert to authenticated
  with check (private.is_rc(club_id) or (private.is_rc_or_skipper(club_id) and exists (
    select 1 from public.incidents i where i.id = incident_id and i.reported_by = (select auth.uid())
  )));
create policy incident_boats_rc on public.incident_boats for update to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));
create policy incident_boats_delete on public.incident_boats for delete to authenticated
  using (private.is_rc(club_id));

create policy incident_comments_select on public.incident_comments for select to authenticated
  using (private.has_any_role(club_id, array['web_admin','club_board','rc_chair','skipper']::public.app_role[]));
create policy incident_comments_insert on public.incident_comments for insert to authenticated
  with check (author_id = (select auth.uid())
    and private.has_any_role(club_id, array['web_admin','club_board','rc_chair','skipper']::public.app_role[]));
create policy incident_comments_delete on public.incident_comments for delete to authenticated
  using (private.is_rc(club_id) or author_id = (select auth.uid()));

-- checklists: members read, RC writes.
create policy checklists_select on public.checklists for select to authenticated
  using (private.is_club_member(club_id));
create policy checklists_write on public.checklists for all to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));

-- checklist_completions: members read; RC creates; RC or the completer updates.
create policy checklist_completions_select on public.checklist_completions for select to authenticated
  using (private.is_club_member(club_id));
create policy checklist_completions_insert on public.checklist_completions for insert to authenticated
  with check (private.is_rc(club_id));
create policy checklist_completions_update on public.checklist_completions for update to authenticated
  using (private.is_rc(club_id) or (completed_by = (select auth.uid()) and private.is_club_member(club_id)))
  with check (private.is_rc(club_id) or (completed_by = (select auth.uid()) and private.is_club_member(club_id)));
create policy checklist_completions_delete on public.checklist_completions for delete to authenticated
  using (private.is_rc(club_id));

-- maintenance_requests (+comments): board/RC/skipper read; RC/admin/skipper
-- create; RC/admin update+delete.
create policy maintenance_requests_select on public.maintenance_requests for select to authenticated
  using (private.has_any_role(club_id, array['web_admin','club_board','rc_chair','skipper']::public.app_role[]));
create policy maintenance_requests_insert on public.maintenance_requests for insert to authenticated
  with check (private.is_rc_or_skipper(club_id));
create policy maintenance_requests_update on public.maintenance_requests for update to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));
create policy maintenance_requests_delete on public.maintenance_requests for delete to authenticated
  using (private.is_rc(club_id));

create policy maintenance_comments_select on public.maintenance_comments for select to authenticated
  using (private.has_any_role(club_id, array['web_admin','club_board','rc_chair','skipper']::public.app_role[]));
create policy maintenance_comments_insert on public.maintenance_comments for insert to authenticated
  with check (author_id = (select auth.uid()) and private.is_rc_or_skipper(club_id));
create policy maintenance_comments_delete on public.maintenance_comments for delete to authenticated
  using (private.is_rc(club_id) or author_id = (select auth.uid()));

-- scheduled_maintenance: board/RC read, RC writes.
create policy scheduled_maintenance_select on public.scheduled_maintenance for select to authenticated
  using (private.has_any_role(club_id, array['web_admin','club_board','rc_chair']::public.app_role[]));
create policy scheduled_maintenance_write on public.scheduled_maintenance for all to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));

-- weather_current: members read; server writes only.
create policy weather_current_select on public.weather_current for select to authenticated
  using (private.is_club_member(club_id));

-- weather_entries: members read; RC creates/updates; web admin deletes.
create policy weather_entries_select on public.weather_entries for select to authenticated
  using (private.is_club_member(club_id));
create policy weather_entries_insert on public.weather_entries for insert to authenticated
  with check (private.is_rc(club_id));
create policy weather_entries_update on public.weather_entries for update to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));
create policy weather_entries_delete on public.weather_entries for delete to authenticated
  using (private.is_web_admin(club_id));

-- weather_alerts: members read, RC writes.
create policy weather_alerts_select on public.weather_alerts for select to authenticated
  using (private.is_club_member(club_id));
create policy weather_alerts_write on public.weather_alerts for all to authenticated
  using (private.is_rc(club_id)) with check (private.is_rc(club_id));

-- chat_messages: members read and post as themselves; RC or author deletes.
create policy chat_messages_select on public.chat_messages for select to authenticated
  using (private.is_club_member(club_id));
create policy chat_messages_insert on public.chat_messages for insert to authenticated
  with check (author_id = (select auth.uid()) and private.is_club_member(club_id));
create policy chat_messages_delete on public.chat_messages for delete to authenticated
  using (private.is_rc(club_id) or author_id = (select auth.uid()));

-- user_profiles: members read; you write your own; web admin deletes.
create policy user_profiles_select on public.user_profiles for select to authenticated
  using (private.is_club_member(club_id));
create policy user_profiles_insert on public.user_profiles for insert to authenticated
  with check (user_id = (select auth.uid()) and private.is_club_member(club_id));
create policy user_profiles_update on public.user_profiles for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()) and private.is_club_member(club_id));
create policy user_profiles_delete on public.user_profiles for delete to authenticated
  using (private.is_web_admin(club_id) or user_id = (select auth.uid()));

-- push_tokens: you manage only your own tokens; nobody else reads them.
create policy push_tokens_own on public.push_tokens for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()) and (club_id is null or private.is_club_member(club_id)));

-- audit_logs: board reads; any member appends as themselves; immutable.
create policy audit_logs_select on public.audit_logs for select to authenticated
  using (private.is_board(club_id));
create policy audit_logs_insert on public.audit_logs for insert to authenticated
  with check (private.is_club_member(club_id) and user_id = (select auth.uid()));

-- server_logs: web admins read; only service_role writes (bypasses RLS).
create policy server_logs_select on public.server_logs for select to authenticated
  using (club_id is not null and private.is_web_admin(club_id));
