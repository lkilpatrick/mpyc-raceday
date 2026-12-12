-- Viewer mode and race-time position rules (Luke, 2026-12-12).
--
--   * Race committee (rc_chair, web_admin, or anyone with a non-declined RC
--     duty slot on the event) sees boat positions live.
--   * Skippers and crew racing in the event see no positions at all while
--     the race is on (outside assistance). They still publish their own.
--   * Everyone else in the club is a race viewer: read-only, positions
--     delayed (5 minutes by default, club_settings 'viewing'.delay_seconds).
--   * Outside the race window (before the start sequence, after scoring
--     begins) members see all tracks.
--
-- Additive only: new helpers, new RPCs, ALTER POLICY (no drops).

-- ---------------------------------------------------------------- helpers

create or replace function private.event_club(p_event uuid)
returns uuid language sql stable security definer set search_path = ''
as $$ select club_id from public.race_events where id = p_event; $$;

-- Assigned to an RC duty slot on this event (pending or confirmed).
create or replace function private.on_rc_duty(p_event uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1
    from public.event_crew_slots s
    join public.members m on m.id = s.member_id
    where s.event_id = p_event
      and s.status <> 'declined'
      and m.user_id = (select auth.uid())
  );
$$;

-- Has an RC duty slot on any of the club's events today (club time zone).
create or replace function private.on_rc_duty_today(p_club uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1
    from public.event_crew_slots s
    join public.members m on m.id = s.member_id
    join public.race_events e on e.id = s.event_id
    join public.clubs c on c.id = e.club_id
    where e.club_id = p_club
      and s.status <> 'declined'
      and m.user_id = (select auth.uid())
      and e.event_date = (now() at time zone c.timezone)::date
  );
$$;

-- RC powers for one event: rc_chair/web_admin, or on duty for it.
create or replace function private.is_rc_for_event(p_event uuid)
returns boolean language sql stable security definer set search_path = ''
as $$ select private.is_rc(private.event_club(p_event)) or private.on_rc_duty(p_event); $$;

-- Has a racing or RC role (or RC duty today). Anyone else is a viewer.
create or replace function private.is_participant(p_club uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select private.has_any_role(p_club, array['web_admin','rc_chair','skipper','crew']::public.app_role[])
      or private.on_rc_duty_today(p_club);
$$;

-- Skipper or crew of a boat checked in to this event.
create or replace function private.racing_in(p_event uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select exists (
    select 1 from public.boat_checkins b
    where b.event_id = p_event
      and (b.skipper_user_id = (select auth.uid()) or b.checked_in_by = (select auth.uid()))
  ) or exists (
    select 1 from public.boat_crew_assignments a
    where a.event_id = p_event
      and a.crew_user_id = (select auth.uid())
      and a.status <> 'declined'
  );
$$;

-- Start sequence through racing: the window where positions are restricted.
create or replace function private.race_live(p_event uuid)
returns boolean language sql stable security definer set search_path = ''
as $$
  select coalesce(
    (select session_status in ('start_pending', 'running') from public.race_events where id = p_event),
    false);
$$;

create or replace function private.viewer_delay(p_club uuid)
returns interval language sql stable security definer set search_path = ''
as $$
  select make_interval(secs => coalesce(
    (select (value ->> 'delay_seconds')::int from public.club_settings
      where club_id = p_club and key = 'viewing'),
    300));
$$;

-- Position rows recorded at p_at for p_event, may this user read them?
create or replace function private.can_see_position(p_club uuid, p_event uuid, p_at timestamptz)
returns boolean language sql stable security definer set search_path = ''
as $$
  select case
    when not private.is_club_member(p_club) then false
    when private.is_rc(p_club) or private.on_rc_duty(p_event) then true
    when not private.race_live(p_event) then true
    when private.racing_in(p_event) then false
    else p_at <= now() - private.viewer_delay(p_club)
  end;
$$;

revoke all on function
  private.event_club(uuid), private.on_rc_duty(uuid), private.on_rc_duty_today(uuid),
  private.is_rc_for_event(uuid), private.is_participant(uuid), private.racing_in(uuid),
  private.race_live(uuid), private.viewer_delay(uuid), private.can_see_position(uuid, uuid, timestamptz)
  from public, anon;
grant execute on function
  private.event_club(uuid), private.on_rc_duty(uuid), private.on_rc_duty_today(uuid),
  private.is_rc_for_event(uuid), private.is_participant(uuid), private.racing_in(uuid),
  private.race_live(uuid), private.viewer_delay(uuid), private.can_see_position(uuid, uuid, timestamptz)
  to authenticated;

-- ------------------------------------------------------- position reads

alter policy live_positions_select on public.live_positions
  using (
    user_id = (select auth.uid())
    or private.is_club_member(club_id)
       and (private.is_rc(club_id) or private.on_rc_duty(event_id) or not private.race_live(event_id))
  );

alter policy track_points_select on public.track_points
  using (user_id = (select auth.uid()) or private.can_see_position(club_id, event_id, recorded_at));

alter policy race_tracks_select on public.race_tracks
  using (
    user_id = (select auth.uid())
    or private.is_club_member(club_id)
       and (private.is_rc(club_id) or private.on_rc_duty(event_id) or not private.race_live(event_id))
  );

-- Viewer feed: each boat's latest point at least the viewer delay old.
-- Empty for racers during their race; live for RC.
create or replace function public.delayed_positions(p_event uuid)
returns table (
  boat_key text, boat_id uuid, sail_number text, boat_name text,
  lat double precision, lon double precision, speed_kts real, heading real,
  recorded_at timestamptz
)
language sql stable security definer set search_path = ''
as $$
  with ctx as (
    select e.club_id,
           case when private.is_rc(e.club_id) or private.on_rc_duty(e.id) or not private.race_live(e.id)
                then now()
                else now() - private.viewer_delay(e.club_id) end as cutoff
    from public.race_events e
    where e.id = p_event
      and private.is_club_member(e.club_id)
      and not (private.race_live(e.id) and private.racing_in(e.id)
               and not private.is_rc(e.club_id) and not private.on_rc_duty(e.id))
  )
  select distinct on (t.boat_key)
         t.boat_key, lp.boat_id, coalesce(lp.sail_number, ''), coalesce(lp.boat_name, ''),
         t.lat, t.lon, t.speed_kts, t.heading, t.recorded_at
  from ctx
  join public.track_points t on t.event_id = p_event and t.recorded_at <= ctx.cutoff
  left join public.live_positions lp on lp.event_id = t.event_id and lp.boat_key = t.boat_key
  order by t.boat_key, t.recorded_at desc;
$$;
revoke all on function public.delayed_positions(uuid) from public, anon;
grant execute on function public.delayed_positions(uuid) to authenticated;

-- ------------------------------------------------- viewers are read-only

alter policy boat_checkins_update on public.boat_checkins
  using (private.is_rc_for_event(event_id) or (checked_in_by = (select auth.uid()) and private.is_participant(club_id)))
  with check (private.is_rc_for_event(event_id) or (checked_in_by = (select auth.uid()) and private.is_participant(club_id)));
alter policy boat_checkins_delete on public.boat_checkins
  using (private.is_rc_for_event(event_id));

alter policy broadcast_acks_insert on public.broadcast_acks
  with check (user_id = (select auth.uid()) and private.is_participant(club_id));

alter policy chat_messages_select on public.chat_messages
  using (private.is_participant(club_id));
alter policy chat_messages_insert on public.chat_messages
  with check (author_id = (select auth.uid()) and private.is_participant(club_id));

alter policy checklist_completions_insert on public.checklist_completions
  with check (private.is_rc(club_id) or (event_id is not null and private.on_rc_duty(event_id)));
alter policy checklist_completions_update on public.checklist_completions
  using (private.is_rc(club_id) or (completed_by = (select auth.uid()) and private.is_participant(club_id)))
  with check (private.is_rc(club_id) or (completed_by = (select auth.uid()) and private.is_participant(club_id)));

alter policy crew_signoffs_insert on public.crew_signoffs
  with check (user_id = (select auth.uid()) and private.is_participant(club_id));

alter policy live_positions_insert on public.live_positions
  with check (private.is_participant(club_id) and (user_id = (select auth.uid()) or private.is_rc_for_event(event_id)));
alter policy live_positions_update on public.live_positions
  using (user_id = (select auth.uid()) or private.is_rc_for_event(event_id))
  with check (private.is_participant(club_id) and (user_id = (select auth.uid()) or private.is_rc_for_event(event_id)));

alter policy race_tracks_insert on public.race_tracks
  with check (private.is_participant(club_id) and user_id = (select auth.uid()));
alter policy race_tracks_update on public.race_tracks
  using (private.is_rc_for_event(event_id) or user_id = (select auth.uid()))
  with check (private.is_participant(club_id) and (private.is_rc_for_event(event_id) or user_id = (select auth.uid())));

alter policy track_points_insert on public.track_points
  with check (private.is_participant(club_id) and user_id = (select auth.uid()));

-- Member directory (contact details) is for participants and the board.
alter policy members_select on public.members
  using (user_id = (select auth.uid()) or private.is_participant(club_id) or private.is_board(club_id));

-- ------------------------------------------------ RC on duty for the event

alter policy race_starts_write on public.race_starts
  using (private.is_rc_for_event(event_id)) with check (private.is_rc_for_event(event_id));
alter policy finish_records_write on public.finish_records
  using (private.is_rc_for_event(event_id)) with check (private.is_rc_for_event(event_id));
alter policy race_events_update on public.race_events
  using (private.is_rc_or_skipper(club_id) or private.on_rc_duty(id))
  with check (private.is_rc_or_skipper(club_id) or private.on_rc_duty(id));
alter policy fleet_broadcasts_insert on public.fleet_broadcasts
  with check (private.is_rc(club_id) or (event_id is not null and private.on_rc_duty(event_id)));
alter policy fleet_broadcasts_update on public.fleet_broadcasts
  using (private.is_rc(club_id) or (event_id is not null and private.on_rc_duty(event_id)))
  with check (private.is_rc(club_id) or (event_id is not null and private.on_rc_duty(event_id)));

-- -------------------------------------------------- joining as a viewer

-- Signed-in user joins a club with no roles (race viewer). Allowed unless
-- the club sets club_settings 'viewing'.open_join = false.
create or replace function public.join_club_as_viewer(p_slug text)
returns uuid language plpgsql security definer set search_path = ''
as $$
declare
  v_club uuid;
  v_open boolean;
begin
  if (select auth.uid()) is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;
  select id into v_club from public.clubs where slug = p_slug and is_active;
  if v_club is null then
    raise exception 'unknown club' using errcode = 'P0002';
  end if;
  select coalesce((value ->> 'open_join')::boolean, true) into v_open
    from public.club_settings where club_id = v_club and key = 'viewing';
  if v_open is false then
    raise exception 'club is not open to viewers' using errcode = '42501';
  end if;
  insert into public.club_memberships (club_id, user_id, roles)
  values (v_club, (select auth.uid()), '{}')
  on conflict do nothing;
  return v_club;
end;
$$;
revoke all on function public.join_club_as_viewer(text) from public, anon;
grant execute on function public.join_club_as_viewer(text) to authenticated;

-- ------------------------------------- Realtime Broadcast (live positions)

-- Private channel 'race:<event_id>:positions'. Boats on the water publish;
-- only RC (role or duty) receives. Viewers use delayed_positions().
-- Requires the client to open the channel with private: true and the
-- project's Realtime "Allow public access" setting turned off.
create or replace function private.race_topic_event(p_topic text)
returns uuid language sql immutable set search_path = ''
as $$
  select case when p_topic ~ '^race:[0-9a-f-]{36}:positions$'
              then split_part(p_topic, ':', 2)::uuid end;
$$;
grant execute on function private.race_topic_event(text) to authenticated;

create policy race_positions_receive on realtime.messages
  for select to authenticated
  using (
    realtime.messages.extension = 'broadcast'
    and private.race_topic_event((select realtime.topic())) is not null
    and private.is_rc_for_event(private.race_topic_event((select realtime.topic())))
  );

create policy race_positions_send on realtime.messages
  for insert to authenticated
  with check (
    realtime.messages.extension = 'broadcast'
    and private.race_topic_event((select realtime.topic())) is not null
    and private.is_participant(private.event_club(private.race_topic_event((select realtime.topic()))))
  );

-- Default viewing settings for the existing club.
insert into public.club_settings (club_id, key, value)
select id, 'viewing', '{"delay_seconds": 300, "open_join": true}'::jsonb
from public.clubs where slug = 'mpyc'
on conflict (club_id, key) do nothing;
