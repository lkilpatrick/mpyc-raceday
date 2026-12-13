-- ════════════════════════════════════════════════════════════════════
-- Push notifications (migration push_notifications).
-- Same pattern as rls_test.sql: one DO block, ALWAYS raises at the end so
-- fixtures roll back. Read the message:
--     PUSH TESTS: <n> passed, 0 failed
-- ════════════════════════════════════════════════════════════════════
do $test$
declare
  club uuid := gen_random_uuid();
  other_club uuid := gen_random_uuid();
  u_rc uuid := gen_random_uuid();       -- rc_chair
  u_duty uuid := gen_random_uuid();     -- RC duty slot, no role
  u_skip uuid := gen_random_uuid();     -- skipper, checked in
  u_crew uuid := gen_random_uuid();     -- crew on that boat
  u_view uuid := gen_random_uuid();     -- member, not racing
  u_board uuid := gen_random_uuid();    -- club_board
  u_out uuid := gen_random_uuid();      -- other club only
  m_duty uuid := gen_random_uuid();
  ev uuid := gen_random_uuid();
  ev_tomorrow uuid := gen_random_uuid();
  boat uuid := gen_random_uuid();
  course uuid := gen_random_uuid();
  inc uuid := gen_random_uuid();
  mr uuid := gen_random_uuid();
  bc uuid := gen_random_uuid();
  passed int := 0;
  failures text[] := '{}';
  n int;
  ok boolean;
  err text;
  r record;
  users uuid[];
  oid bigint;
begin
  insert into auth.users (id, email, aud, role)
  select u, 'pt-' || u || '@test.invalid', 'authenticated', 'authenticated'
  from unnest(array[u_rc, u_duty, u_skip, u_crew, u_view, u_board, u_out]) u;
  insert into public.clubs (id, slug, name, short_name, timezone) values
    (club, 'pt-' || substr(club::text, 1, 8), 'Push Club', 'PC', 'UTC'),
    (other_club, 'pt-' || substr(other_club::text, 1, 8), 'Other Club', 'OC', 'UTC');
  insert into public.club_memberships (club_id, user_id, roles) values
    (club, u_rc, '{rc_chair}'), (club, u_duty, '{}'), (club, u_skip, '{skipper}'),
    (club, u_crew, '{crew}'), (club, u_view, '{}'), (club, u_board, '{club_board}'),
    (other_club, u_out, '{skipper}');
  insert into public.members (id, club_id, user_id, first_name) values (m_duty, club, u_duty, 'Dee');
  insert into public.boats (id, club_id, sail_number, boat_name) values (boat, club, '42', 'Answer');
  insert into public.courses (id, club_id, course_number, name)
  values (course, club, '99', 'Windward Leeward');
  insert into public.race_events (id, club_id, name, event_date) values
    (ev, club, 'Sunday Series', (now() at time zone 'UTC')::date),
    (ev_tomorrow, club, 'Monday Beer Can', (now() at time zone 'UTC')::date + 1);
  insert into public.boat_checkins (club_id, event_id, boat_id, sail_number, skipper_user_id, checked_in_by)
  values (club, ev, boat, '42', u_skip, u_skip);
  insert into public.boat_crew_assignments (id, club_id, event_id, boat_id, crew_user_id, status, assigned_by)
  values (bc, club, ev, boat, u_crew, 'confirmed', u_skip);
  insert into public.push_tokens (token, user_id, club_id, platform) values
    ('tok-rc', u_rc, club, 'ios'), ('tok-duty', u_duty, club, 'android'),
    ('tok-skip', u_skip, club, 'android'), ('tok-crew', u_crew, club, 'ios'),
    ('tok-view', u_view, club, 'android'), ('tok-out', u_out, other_club, 'android');

  -- Crew assignment notifies the crew, not the skipper who assigned them.
  select user_ids into users from public.push_outbox where dedupe_key like 'crew_assignment:' || bc || '%';
  if users = array[u_crew] then passed := passed + 1;
  else failures := failures || ('crew assignment audience: ' || coalesce(users::text, 'none')); end if;

  -- Duty slot notifies the member's user.
  insert into public.event_crew_slots (club_id, event_id, role, member_id) values (club, ev, 'signal_boat', m_duty);
  select user_ids into users from public.push_outbox where kind = 'duty_assignment';
  if users = array[u_duty] then passed := passed + 1;
  else failures := failures || ('duty audience: ' || coalesce(users::text, 'none')); end if;

  -- Broadcast to everyone: all members of this club except the sender.
  insert into public.fleet_broadcasts (club_id, event_id, sent_by, message, target)
  values (club, ev, u_rc, 'Postponed 15 minutes', 'everyone');
  select user_ids into users from public.push_outbox where kind = 'broadcast' order by id desc limit 1;
  if cardinality(users) = 5 and not (u_rc = any (users)) and not (u_out = any (users)) then passed := passed + 1;
  else failures := failures || ('broadcast everyone: ' || coalesce(users::text, 'none')); end if;

  -- Skippers only: just the checked-in skipper.
  insert into public.fleet_broadcasts (club_id, event_id, sent_by, message, target)
  values (club, ev, u_rc, 'Skippers meeting', 'skippers_only');
  select user_ids into users from public.push_outbox where kind = 'broadcast' order by id desc limit 1;
  if users = array[u_skip] then passed := passed + 1;
  else failures := failures || ('broadcast skippers: ' || coalesce(users::text, 'none')); end if;

  -- Onshore: members not racing in the event.
  insert into public.fleet_broadcasts (club_id, event_id, sent_by, message, target)
  values (club, ev, u_rc, 'Bar opens at 5', 'onshore');
  select user_ids into users from public.push_outbox where kind = 'broadcast' order by id desc limit 1;
  if not (u_skip = any (users)) and not (u_crew = any (users)) and u_view = any (users) then passed := passed + 1;
  else failures := failures || ('broadcast onshore: ' || coalesce(users::text, 'none')); end if;

  -- Demo broadcasts never push.
  select count(*) into n from public.push_outbox;
  insert into public.fleet_broadcasts (club_id, event_id, sent_by, message, is_demo)
  values (club, ev, u_rc, 'demo', true);
  if (select count(*) from public.push_outbox) = n then passed := passed + 1;
  else failures := failures || 'demo broadcast pushed'::text; end if;

  -- Course selected: racers and RC.
  update public.race_events set course_id = course where id = ev;
  select user_ids into users from public.push_outbox where kind = 'course_selected';
  if users @> array[u_skip, u_crew, u_duty, u_rc] and not (u_view = any (users)) then passed := passed + 1;
  else failures := failures || ('course audience: ' || coalesce(users::text, 'none')); end if;

  -- Fleet notification to a boat reaches its skipper and crew.
  insert into public.fleet_notifications (club_id, event_id, type, boat_id, sail_number, message)
  values (club, ev, 'penalty', boat, '42', 'OCS race 1');
  select user_ids into users from public.push_outbox where kind = 'fleet_notification';
  if users @> array[u_skip, u_crew] and cardinality(users) = 2 then passed := passed + 1;
  else failures := failures || ('fleet notification audience: ' || coalesce(users::text, 'none')); end if;

  -- Incident: RC chair and board, not the reporter.
  insert into public.incidents (id, club_id, event_id, reported_by, description)
  values (inc, club, ev, u_skip, 'Port/starboard at the windward mark');
  select user_ids into users from public.push_outbox where kind = 'incident';
  if users @> array[u_rc, u_board] and cardinality(users) = 2 then passed := passed + 1;
  else failures := failures || ('incident audience: ' || coalesce(users::text, 'none')); end if;

  update public.incidents set status = 'hearing_scheduled',
    hearing = '{"scheduledAt":"18:00","location":"Clubhouse"}' where id = inc;
  select user_ids into users from public.push_outbox where kind = 'hearing';
  if users @> array[u_skip, u_rc] then passed := passed + 1;
  else failures := failures || ('hearing audience: ' || coalesce(users::text, 'none')); end if;

  -- Maintenance assignment.
  insert into public.maintenance_requests (id, club_id, title) values (mr, club, 'Fix outboard');
  update public.maintenance_requests set assigned_to = u_view where id = mr;
  select user_ids into users from public.push_outbox where kind = 'maintenance';
  if users = array[u_view] then passed := passed + 1;
  else failures := failures || ('maintenance audience: ' || coalesce(users::text, 'none')); end if;

  -- Weather alert for an event: racers and RC.
  insert into public.weather_alerts (club_id, event_id, message) values (club, ev, 'Gusts 30 kt');
  select user_ids into users from public.push_outbox where kind = 'weather';
  if users @> array[u_skip, u_crew, u_rc, u_duty] and not (u_view = any (users)) then passed := passed + 1;
  else failures := failures || ('weather audience: ' || coalesce(users::text, 'none')); end if;

  -- Reminders for tomorrow are idempotent.
  insert into public.event_crew_slots (club_id, event_id, role, member_id) values (club, ev_tomorrow, 'pro', m_duty);
  n := public.enqueue_race_reminders();
  ok := n = 1;
  n := public.enqueue_race_reminders();
  ok := ok and n = 0;
  if ok then passed := passed + 1; else failures := failures || 'reminders not idempotent'::text; end if;

  -- A user cannot read the outbox or call the Worker API.
  perform set_config('request.jwt.claims', json_build_object('sub', u_rc, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.push_outbox;
  ok := n = 0;
  begin
    perform * from public.claim_push_batch(10);
    ok := false;
  exception when insufficient_privilege then null;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'members can reach outbox'::text; end if;

  -- A device token moves to whoever registers it last; non-members can't.
  perform set_config('request.jwt.claims', json_build_object('sub', u_view, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.register_push_token('tok-skip-device-000000000', 'android', club, '1.0.0');
  perform public.register_push_token('tok-rc-shared-device-00000', 'ios', club, '1.0.0');
  ok := true;
  begin
    perform public.register_push_token('tok-out-club-000000000000', 'ios', other_club, '1.0.0');
    ok := false;
  exception when insufficient_privilege then null;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', u_rc, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.register_push_token('tok-rc-shared-device-00000', 'ios', club, '1.0.1');
  execute 'reset role';
  ok := ok and (select user_id from public.push_tokens where token = 'tok-rc-shared-device-00000') = u_rc
           and (select user_id from public.push_tokens where token = 'tok-skip-device-000000000') = u_view;
  if ok then passed := passed + 1; else failures := failures || 'register_push_token'::text; end if;

  -- Preferences: own rows only.
  perform set_config('request.jwt.claims', json_build_object('sub', u_view, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  ok := true;
  insert into public.notification_preferences (user_id, club_id, kind, enabled) values (u_view, club, 'broadcast', false);
  begin
    insert into public.notification_preferences (user_id, club_id, kind, enabled) values (u_crew, club, 'broadcast', false);
    ok := false;
  exception when others then null;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'preferences not owner-only'::text; end if;

  -- Claim honours opt-outs and members.notifications_enabled; never other clubs' tokens.
  update public.members set notifications_enabled = false where id = m_duty;
  update public.push_outbox set status = 'sent' where kind <> 'broadcast';
  ok := true;
  for r in select * from public.claim_push_batch(100) loop
    if r.tokens @> '[{"token":"tok-view"}]' or r.tokens @> '[{"token":"tok-duty"}]'
       or r.tokens @> '[{"token":"tok-out"}]' then ok := false; end if;
  end loop;
  if ok then passed := passed + 1; else failures := failures || 'claim ignored opt-outs'::text; end if;
  select count(*) into n from public.push_outbox where status = 'sending';
  if n = 3 then passed := passed + 1; else failures := failures || ('claimed ' || n || ' rows, wanted 3'); end if;

  -- Complete: dead tokens deleted, broadcast delivery_count updated, retry back-off.
  select id into oid from public.push_outbox where kind = 'broadcast' and status = 'sending' order by id limit 1;
  perform public.complete_push(oid, 3, 1, 'UNREGISTERED', array['tok-crew']);
  ok := not exists (select 1 from public.push_tokens where token = 'tok-crew')
    and (select status from public.push_outbox where id = oid) = 'sent'
    and (select delivery_count from public.fleet_broadcasts where id = (
           select (data ->> 'broadcast_id')::uuid from public.push_outbox where id = oid)) = 3;
  if ok then passed := passed + 1; else failures := failures || 'complete_push success path'::text; end if;

  select id into oid from public.push_outbox where status = 'sending' order by id limit 1;
  perform public.complete_push(oid, 0, 2, 'UNAVAILABLE', '{}');
  select * into r from public.push_outbox where id = oid;
  if r.status = 'pending' and r.send_after > now() then passed := passed + 1;
  else failures := failures || ('retry path: ' || r.status); end if;

  -- Dispatch ping uses Vault secrets when present (stubbed pg_net in tests).
  begin
    insert into vault.secrets (name, secret) values
      ('push_dispatch_url', 'https://example.invalid/api/push/dispatch'), ('push_dispatch_secret', 's3cret');
    insert into public.weather_alerts (club_id, message) values (club, 'Small craft advisory');
    select count(*) into n from net.calls where url = 'https://example.invalid/api/push/dispatch';
    ok := n >= 1;
  exception when undefined_table then ok := true;  -- real Supabase: no net.calls table
  end;
  if ok then passed := passed + 1; else failures := failures || 'dispatch ping not sent'::text; end if;

  raise exception 'PUSH TESTS: % passed, % failed%', passed, coalesce(array_length(failures, 1), 0),
    case when array_length(failures, 1) > 0 then E'\n  - ' || array_to_string(failures, E'\n  - ') else '' end;
end
$test$;
