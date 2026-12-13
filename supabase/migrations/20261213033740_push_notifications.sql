-- ════════════════════════════════════════════════════════════════════
-- Push notifications (FCM for iOS + Android, sent by the club Worker).
--
-- Source-table triggers resolve the audience to user ids and insert one
-- row per notification into push_outbox. A statement trigger pings the
-- Worker (pg_net, URL + secret from Vault) so sends are near-instant; the
-- Worker cron drains anything the ping missed. The Worker calls
-- claim_push_batch / complete_push with the service-role key.
-- See docs/PUSH_NOTIFICATIONS_PLAN.md and docs/PUSH_SETUP.md.
-- ════════════════════════════════════════════════════════════════════

-- ── Device tokens: extra bookkeeping on the existing table ───────────
alter table public.push_tokens
  add column if not exists app_version  text,
  add column if not exists last_seen_at timestamptz not null default now();

-- Register this device for the signed-in user. A token moves to whoever
-- signed in last on that device (the owner-only RLS policy can't do that).
create or replace function public.register_push_token(
  p_token text, p_platform text, p_club uuid default null, p_app_version text default null)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
begin
  if v_uid is null then
    raise exception 'Not signed in' using errcode = '42501';
  end if;
  if p_club is not null and not private.is_club_member(p_club) then
    raise exception 'Not a member of this club' using errcode = '42501';
  end if;
  if length(coalesce(p_token, '')) not between 20 and 4096
     or p_platform not in ('ios', 'android', 'web') then
    raise exception 'Invalid push token' using errcode = '22023';
  end if;
  insert into public.push_tokens (token, user_id, club_id, platform, app_version, last_seen_at)
  values (p_token, v_uid, p_club, p_platform, left(p_app_version, 40), now())
  on conflict (token) do update
    set user_id = excluded.user_id, club_id = excluded.club_id, platform = excluded.platform,
        app_version = excluded.app_version, last_seen_at = now();
end;
$$;
revoke all on function public.register_push_token(text, text, uuid, text) from public, anon;
grant execute on function public.register_push_token(text, text, uuid, text) to authenticated;

-- ── Per-user, per-kind opt-outs (absent row = enabled) ───────────────
create table public.notification_preferences (
  user_id     uuid not null references auth.users(id) on delete cascade,
  club_id     uuid not null references public.clubs(id) on delete cascade,
  kind        text not null,
  enabled     boolean not null default true,
  updated_at  timestamptz not null default now(),
  primary key (user_id, club_id, kind)
);
create index notification_preferences_club_idx on public.notification_preferences (club_id);
create trigger notification_preferences_updated_at before update on public.notification_preferences
  for each row execute function private.set_updated_at();
alter table public.notification_preferences enable row level security;
create policy notification_preferences_own on public.notification_preferences
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()) and private.is_club_member(club_id));

-- ── Outbox: one row per notification; service role only ──────────────
create table public.push_outbox (
  id            bigint generated always as identity primary key,
  club_id       uuid not null references public.clubs(id) on delete cascade,
  kind          text not null,
  title         text not null,
  body          text not null default '',
  data          jsonb not null default '{}'::jsonb,   -- string values only (FCM data)
  user_ids      uuid[] not null default '{}',
  dedupe_key    text unique,
  status        text not null default 'pending'
                check (status in ('pending', 'sending', 'sent', 'failed', 'skipped')),
  attempts      integer not null default 0,
  send_after    timestamptz not null default now(),
  sent_count    integer not null default 0,
  failed_count  integer not null default 0,
  last_error    text,
  created_at    timestamptz not null default now(),
  processed_at  timestamptz
);
create index push_outbox_due_idx on public.push_outbox (status, send_after);
create index push_outbox_club_idx on public.push_outbox (club_id, created_at desc);
alter table public.push_outbox enable row level security;
-- No policies: only the service role (which bypasses RLS) reads or writes.
-- Board members can see delivery results through push_outbox_summary below.

-- ── Audience helpers ─────────────────────────────────────────────────
create or replace function private.club_user_ids(p_club uuid, p_roles public.app_role[] default null)
returns uuid[]
language sql stable security definer set search_path = ''
as $$
  select coalesce(array_agg(distinct m.user_id), '{}')
  from public.club_memberships m
  where m.club_id = p_club
    and (p_roles is null or m.roles && p_roles);
$$;

-- Skippers checked in to the event plus crew assigned to their boats.
create or replace function private.event_racer_user_ids(p_event uuid, p_skippers_only boolean default false)
returns uuid[]
language sql stable security definer set search_path = ''
as $$
  select coalesce(array_agg(distinct u) filter (where u is not null), '{}')
  from (
    select c.skipper_user_id as u from public.boat_checkins c where c.event_id = p_event
    union all
    select a.crew_user_id from public.boat_crew_assignments a
    where a.event_id = p_event and not p_skippers_only and a.status <> 'declined'
  ) s;
$$;

-- Everyone on RC duty for the event plus the club's RC chairs.
create or replace function private.event_rc_user_ids(p_event uuid)
returns uuid[]
language sql stable security definer set search_path = ''
as $$
  select coalesce(array_agg(distinct u) filter (where u is not null), '{}')
  from (
    select mb.user_id as u
    from public.event_crew_slots s
    join public.members mb on mb.id = s.member_id
    where s.event_id = p_event and s.status <> 'declined'
    union all
    select unnest(private.club_user_ids(e.club_id, array['rc_chair']::public.app_role[]))
    from public.race_events e where e.id = p_event
  ) s;
$$;

-- Boat's skipper(s) and crew for one event (or any event if p_event is null).
create or replace function private.boat_user_ids(p_boat uuid, p_event uuid)
returns uuid[]
language sql stable security definer set search_path = ''
as $$
  select coalesce(array_agg(distinct u) filter (where u is not null), '{}')
  from (
    select c.skipper_user_id as u from public.boat_checkins c
    where c.boat_id = p_boat and (p_event is null or c.event_id = p_event)
    union all
    select a.crew_user_id from public.boat_crew_assignments a
    where a.boat_id = p_boat and (p_event is null or a.event_id = p_event)
      and a.status <> 'declined'
  ) s;
$$;

create or replace function private.enqueue_push(
  p_club uuid, p_kind text, p_title text, p_body text, p_data jsonb,
  p_users uuid[], p_exclude uuid default null, p_dedupe text default null,
  p_send_after timestamptz default now())
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_users uuid[];
begin
  select coalesce(array_agg(distinct u), '{}') into v_users
  from unnest(p_users) u
  where u is not null and u is distinct from p_exclude;
  if cardinality(v_users) = 0 then
    return;
  end if;
  insert into public.push_outbox (club_id, kind, title, body, data, user_ids, dedupe_key, send_after)
  values (p_club, p_kind, left(p_title, 120), left(coalesce(p_body, ''), 1000),
          coalesce(p_data, '{}'::jsonb) || jsonb_build_object('kind', p_kind),
          v_users, p_dedupe, p_send_after)
  on conflict (dedupe_key) do nothing;
end;
$$;

-- ── Source triggers ──────────────────────────────────────────────────
create or replace function private.push_on_fleet_broadcast()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_users uuid[];
begin
  if new.is_demo then return new; end if;
  if new.target = 'skippers_only' then
    v_users := case when new.event_id is not null
                    then private.event_racer_user_ids(new.event_id, true)
                    else private.club_user_ids(new.club_id, array['skipper']::public.app_role[]) end;
  elsif new.target = 'onshore' and new.event_id is not null then
    select coalesce(array_agg(u), '{}') into v_users
    from unnest(private.club_user_ids(new.club_id)) u
    where u <> all (private.event_racer_user_ids(new.event_id));
  else
    v_users := private.club_user_ids(new.club_id);
  end if;
  perform private.enqueue_push(
    new.club_id, 'broadcast',
    case when new.requires_ack then 'RC notice (please acknowledge)' else 'Race Committee' end,
    new.message,
    jsonb_build_object('route', coalesce('/skipper-race/' || new.event_id::text, '/home'),
                       'broadcast_id', new.id::text),
    v_users, new.sent_by, 'broadcast:' || new.id::text);
  return new;
end;
$$;
create trigger fleet_broadcasts_push after insert on public.fleet_broadcasts
  for each row execute function private.push_on_fleet_broadcast();

create or replace function private.push_on_fleet_notification()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  perform private.enqueue_push(
    new.club_id, 'fleet_notification',
    coalesce(nullif(trim(coalesce(new.sail_number, '') || ' ' || coalesce(new.boat_name, '')), ''), 'RaceDay'),
    new.message,
    jsonb_build_object('route', '/home', 'notification_id', new.id::text),
    case when new.user_id is not null then array[new.user_id]
         when new.boat_id is not null then private.boat_user_ids(new.boat_id, new.event_id)
         else '{}'::uuid[] end,
    null, 'fleet_notification:' || new.id::text);
  return new;
end;
$$;
create trigger fleet_notifications_push after insert on public.fleet_notifications
  for each row execute function private.push_on_fleet_notification();

create or replace function private.push_on_course_selected()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_course text;
begin
  if new.course_id is null or new.course_id is not distinct from old.course_id then
    return new;
  end if;
  select c.name into v_course from public.courses c where c.id = new.course_id;
  perform private.enqueue_push(
    new.club_id, 'course_selected', 'Course posted: ' || coalesce(v_course, 'see app'),
    new.name || ' race ' || new.race_number,
    jsonb_build_object('route', '/courses/display/' || new.course_id::text, 'event_id', new.id::text),
    private.event_racer_user_ids(new.id) || private.event_rc_user_ids(new.id),
    (select auth.uid()),
    'course:' || new.id::text || ':' || new.race_number || ':' || new.course_id::text);
  return new;
end;
$$;
create trigger race_events_course_push after update of course_id on public.race_events
  for each row execute function private.push_on_course_selected();

create or replace function private.push_on_crew_assignment()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_event text;
  v_boat text;
begin
  if new.crew_user_id is null
     or (tg_op = 'UPDATE' and new.crew_user_id is not distinct from old.crew_user_id) then
    return new;
  end if;
  select e.name into v_event from public.race_events e where e.id = new.event_id;
  select nullif(b.boat_name, '') into v_boat from public.boats b where b.id = new.boat_id;
  perform private.enqueue_push(
    new.club_id, 'crew_assignment', 'You''re crewing' || coalesce(' on ' || v_boat, ''),
    coalesce(v_event, 'Upcoming race') || ': open RaceDay to confirm.',
    jsonb_build_object('route', '/crew-home', 'assignment_id', new.id::text),
    array[new.crew_user_id], new.assigned_by,
    'crew_assignment:' || new.id::text || ':' || new.crew_user_id::text);
  return new;
end;
$$;
create trigger boat_crew_assignments_push after insert or update of crew_user_id on public.boat_crew_assignments
  for each row execute function private.push_on_crew_assignment();

create or replace function private.push_on_duty_slot()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_user uuid;
  v_event record;
begin
  if new.member_id is null
     or (tg_op = 'UPDATE' and new.member_id is not distinct from old.member_id) then
    return new;
  end if;
  select mb.user_id into v_user from public.members mb where mb.id = new.member_id;
  select e.name, e.event_date into v_event from public.race_events e where e.id = new.event_id;
  perform private.enqueue_push(
    new.club_id, 'duty_assignment', 'RC duty: ' || replace(new.role::text, '_', ' '),
    coalesce(v_event.name, 'Race day') || ' on ' || to_char(v_event.event_date, 'Dy Mon DD'),
    jsonb_build_object('route', '/schedule/event/' || new.event_id::text, 'event_id', new.event_id::text),
    array[v_user], (select auth.uid()),
    'duty:' || new.id::text || ':' || new.member_id::text);
  return new;
end;
$$;
create trigger event_crew_slots_push after insert or update of member_id on public.event_crew_slots
  for each row execute function private.push_on_duty_slot();

create or replace function private.push_on_incident()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    perform private.enqueue_push(
      new.club_id, 'incident', 'Incident reported',
      coalesce(nullif(new.event_name, ''), 'Race') || coalesce(' R' || new.race_number, '') ||
        ': ' || left(new.description, 140),
      jsonb_build_object('route', '/incidents/detail/' || new.id::text, 'incident_id', new.id::text),
      private.club_user_ids(new.club_id, array['rc_chair', 'club_board']::public.app_role[]),
      new.reported_by, 'incident:' || new.id::text);
  elsif new.status = 'hearing_scheduled' and old.status is distinct from 'hearing_scheduled' then
    perform private.enqueue_push(
      new.club_id, 'hearing', 'Protest hearing scheduled',
      coalesce(new.hearing ->> 'scheduledAt', 'Time to be confirmed') ||
        coalesce(' at ' || (new.hearing ->> 'location'), ''),
      jsonb_build_object('route', '/incidents/detail/' || new.id::text, 'incident_id', new.id::text),
      array[new.reported_by] || private.club_user_ids(new.club_id, array['rc_chair']::public.app_role[]),
      (select auth.uid()), 'hearing:' || new.id::text || ':' || coalesce(new.hearing ->> 'scheduledAt', ''));
  end if;
  return new;
end;
$$;
create trigger incidents_push after insert or update of status on public.incidents
  for each row execute function private.push_on_incident();

create or replace function private.push_on_maintenance_assigned()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if new.assigned_to is null or new.assigned_to is not distinct from old.assigned_to then
    return new;
  end if;
  perform private.enqueue_push(
    new.club_id, 'maintenance', 'Maintenance assigned to you',
    coalesce(nullif(new.boat_name, '') || ': ', '') || new.title,
    jsonb_build_object('route', '/maintenance/detail/' || new.id::text, 'request_id', new.id::text),
    array[new.assigned_to], (select auth.uid()),
    'maintenance:' || new.id::text || ':' || new.assigned_to::text);
  return new;
end;
$$;
create trigger maintenance_requests_push after update of assigned_to on public.maintenance_requests
  for each row execute function private.push_on_maintenance_assigned();

create or replace function private.push_on_weather_alert()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  perform private.enqueue_push(
    new.club_id, 'weather', 'Weather alert', new.message,
    jsonb_build_object('route', '/weather', 'alert_id', new.id::text),
    case when new.event_id is not null
         then private.event_racer_user_ids(new.event_id) || private.event_rc_user_ids(new.event_id)
         else private.club_user_ids(new.club_id) end,
    new.created_by, 'weather:' || new.id::text);
  return new;
end;
$$;
create trigger weather_alerts_push after insert on public.weather_alerts
  for each row execute function private.push_on_weather_alert();

-- ── Scheduled: duty and crew reminders for tomorrow's events ─────────
-- Called by the Worker cron. Dedupe keys make repeat calls harmless.
create or replace function public.enqueue_race_reminders()
returns integer
language plpgsql security definer set search_path = ''
as $$
declare
  v_before integer;
  r record;
begin
  select count(*) into v_before from public.push_outbox;
  for r in
    select e.id, e.club_id, e.name, e.start_time
    from public.race_events e
    join public.clubs c on c.id = e.club_id
    where e.event_date = (now() at time zone c.timezone)::date + 1
      and e.status <> 'cancelled'
  loop
    perform private.enqueue_push(
      r.club_id, 'duty_reminder', 'RC duty tomorrow',
      r.name || coalesce(' at ' || to_char(r.start_time, 'HH24:MI'), ''),
      jsonb_build_object('route', '/schedule/event/' || r.id::text, 'event_id', r.id::text),
      (select coalesce(array_agg(mb.user_id), '{}') from public.event_crew_slots s
         join public.members mb on mb.id = s.member_id
        where s.event_id = r.id and s.status <> 'declined'),
      null, 'duty_reminder:' || r.id::text);
    perform private.enqueue_push(
      r.club_id, 'crew_reminder', 'Racing tomorrow',
      r.name || coalesce(' at ' || to_char(r.start_time, 'HH24:MI'), ''),
      jsonb_build_object('route', '/crew-home', 'event_id', r.id::text),
      (select coalesce(array_agg(a.crew_user_id), '{}') from public.boat_crew_assignments a
        where a.event_id = r.id and a.status <> 'declined'),
      null, 'crew_reminder:' || r.id::text);
  end loop;
  return (select count(*) from public.push_outbox) - v_before;
end;
$$;

-- ── Worker API (service role only) ───────────────────────────────────
-- Claims due rows and returns each with the device tokens of users who
-- have notifications on. Rows stuck in 'sending' for 5 minutes are retried.
create or replace function public.claim_push_batch(p_limit integer default 50)
returns table (id bigint, club_id uuid, kind text, title text, body text, data jsonb, tokens jsonb)
language plpgsql security definer set search_path = ''
as $$
begin
  return query
  with due as (
    select o.id from public.push_outbox o
    where (o.status = 'pending' and o.send_after <= now())
       or (o.status = 'sending' and o.processed_at < now() - interval '5 minutes')
    order by o.id
    limit greatest(1, least(p_limit, 500))
    for update skip locked
  ), claimed as (
    update public.push_outbox o
       set status = 'sending', attempts = o.attempts + 1, processed_at = now()
      from due where o.id = due.id
    returning o.*
  )
  select c.id, c.club_id, c.kind, c.title, c.body, c.data,
         coalesce((
           select jsonb_agg(jsonb_build_object('token', t.token, 'platform', t.platform, 'user_id', t.user_id))
           from public.push_tokens t
           where t.user_id = any (c.user_ids)
             and (t.club_id is null or t.club_id = c.club_id)
             and not exists (select 1 from public.members mb
                             where mb.club_id = c.club_id and mb.user_id = t.user_id
                               and mb.notifications_enabled = false)
             and not exists (select 1 from public.notification_preferences p
                             where p.user_id = t.user_id and p.club_id = c.club_id
                               and p.kind = c.kind and not p.enabled)
         ), '[]'::jsonb)
  from claimed c;
end;
$$;

-- Records the result. Dead tokens (FCM UNREGISTERED / invalid) are deleted.
-- A row with transient failures and no successes goes back to pending
-- (exponential back-off) until 5 attempts, then 'failed'.
create or replace function public.complete_push(
  p_id bigint, p_sent integer, p_failed integer,
  p_error text default null, p_dead_tokens text[] default '{}')
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_row public.push_outbox;
  v_retry boolean;
begin
  delete from public.push_tokens where token = any (coalesce(p_dead_tokens, '{}'));
  select * into v_row from public.push_outbox where id = p_id for update;
  if not found then return; end if;
  v_retry := p_sent = 0 and p_failed > 0 and v_row.attempts < 5;
  update public.push_outbox
     set status = case when v_retry then 'pending'
                       when p_sent > 0 then 'sent'
                       when p_failed > 0 then 'failed'
                       else 'skipped' end,
         send_after = case when v_retry then now() + (interval '1 minute' * power(2, v_row.attempts))
                           else send_after end,
         sent_count = sent_count + p_sent,
         failed_count = p_failed,
         last_error = p_error,
         processed_at = now()
   where id = p_id;
  if v_row.data ? 'broadcast_id' and p_sent > 0 then
    update public.fleet_broadcasts
       set delivery_count = delivery_count + p_sent
     where id = (v_row.data ->> 'broadcast_id')::uuid;
  end if;
end;
$$;

revoke all on function public.claim_push_batch(integer) from public, anon, authenticated;
revoke all on function public.complete_push(bigint, integer, integer, text, text[]) from public, anon, authenticated;
revoke all on function public.enqueue_race_reminders() from public, anon, authenticated;
grant execute on function public.claim_push_batch(integer) to service_role;
grant execute on function public.complete_push(bigint, integer, integer, text, text[]) to service_role;
grant execute on function public.enqueue_race_reminders() to service_role;

-- Delivery results for board members and web admins (no tokens, no user ids).
create or replace function public.push_outbox_summary(p_club uuid, p_limit integer default 50)
returns table (id bigint, kind text, title text, status text, recipients integer,
               sent_count integer, failed_count integer, last_error text, created_at timestamptz)
language sql stable security definer set search_path = ''
as $$
  select o.id, o.kind, o.title, o.status, cardinality(o.user_ids), o.sent_count,
         o.failed_count, o.last_error, o.created_at
  from public.push_outbox o
  where o.club_id = p_club and (private.is_board(p_club) or private.is_web_admin(p_club))
  order by o.id desc
  limit least(greatest(p_limit, 1), 200);
$$;
revoke all on function public.push_outbox_summary(uuid, integer) from public, anon;
grant execute on function public.push_outbox_summary(uuid, integer) to authenticated;

-- ── Instant dispatch ping (optional; cron is the fallback) ───────────
-- Needs pg_net plus Vault secrets 'push_dispatch_url' (the Worker's
-- https://<host>/api/push/dispatch) and 'push_dispatch_secret'. Any error
-- here is swallowed so a notification never blocks the source write.
create or replace function private.ping_push_dispatch()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare
  v_url text;
  v_secret text;
begin
  begin
    select decrypted_secret into v_url from vault.decrypted_secrets where name = 'push_dispatch_url';
    select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'push_dispatch_secret';
    if v_url is not null and v_secret is not null then
      perform net.http_post(
        url := v_url,
        headers := jsonb_build_object('content-type', 'application/json',
                                      'authorization', 'Bearer ' || v_secret),
        body := '{}'::jsonb,
        timeout_milliseconds := 2000);
    end if;
  exception when others then
    null;
  end;
  return null;
end;
$$;
create trigger push_outbox_ping after insert on public.push_outbox
  for each statement execute function private.ping_push_dispatch();

do $$
begin
  create extension if not exists pg_net;
exception when others then
  raise notice 'pg_net unavailable (%); Worker cron will deliver pushes', sqlerrm;
end $$;
