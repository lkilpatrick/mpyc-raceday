-- ════════════════════════════════════════════════════════════════════
-- Viewer mode and race-time position rules (migration viewer_mode).
-- Same pattern as rls_test.sql: one DO block, impersonates each user,
-- ALWAYS raises at the end so fixtures roll back. Read the message:
--     VIEWER TESTS: <n> passed, 0 failed
-- ════════════════════════════════════════════════════════════════════
do $test$
declare
  club uuid := gen_random_uuid();
  u_rc uuid := gen_random_uuid();        -- rc_chair role
  u_duty uuid := gen_random_uuid();      -- no role, RC duty slot today
  u_skip uuid := gen_random_uuid();      -- skipper, checked in to the race
  u_crew uuid := gen_random_uuid();      -- crew, assigned to that boat
  u_idle uuid := gen_random_uuid();      -- skipper role, not racing today
  u_view uuid := gen_random_uuid();      -- no roles: race viewer
  u_new uuid := gen_random_uuid();       -- not a member yet
  m_duty uuid := gen_random_uuid();
  ev uuid := gen_random_uuid();
  boat uuid := gen_random_uuid();
  slug text := 'vt-' || substr(gen_random_uuid()::text, 1, 8);
  passed int := 0;
  failures text[] := '{}';
  n int;
  ok boolean;
  err text;
  t timestamptz;

begin
  insert into auth.users (id, email, aud, role)
  select u, 'vt-' || u || '@test.invalid', 'authenticated', 'authenticated'
  from unnest(array[u_rc, u_duty, u_skip, u_crew, u_idle, u_view, u_new]) u;

  insert into public.clubs (id, slug, name, short_name, timezone)
  values (club, slug, 'Viewer Club', 'VC', 'UTC');
  insert into public.club_memberships (club_id, user_id, roles) values
    (club, u_rc, '{rc_chair}'), (club, u_duty, '{}'), (club, u_skip, '{skipper}'),
    (club, u_crew, '{crew}'), (club, u_idle, '{skipper}'), (club, u_view, '{}');
  insert into public.members (id, club_id, user_id, first_name) values (m_duty, club, u_duty, 'Dee');
  insert into public.boats (id, club_id, sail_number, boat_name) values (boat, club, '42', 'Answer');
  insert into public.race_events (id, club_id, name, event_date, session_status)
  values (ev, club, 'Live Race', (now() at time zone 'UTC')::date, 'running');
  insert into public.event_crew_slots (club_id, event_id, role, member_id) values (club, ev, 'signal_boat', m_duty);
  insert into public.boat_checkins (club_id, event_id, boat_id, sail_number, skipper_user_id, checked_in_by)
  values (club, ev, boat, '42', u_skip, u_skip);
  insert into public.boat_crew_assignments (club_id, event_id, boat_id, crew_user_id, status)
  values (club, ev, boat, u_crew, 'confirmed');
  insert into public.live_positions (club_id, event_id, boat_key, boat_id, user_id, sail_number, lat, lon)
  values (club, ev, '42', boat, u_skip, '42', 36.6, -121.9);
  insert into public.track_points (club_id, event_id, boat_key, user_id, recorded_at, lat, lon) values
    (club, ev, '42', u_skip, now() - interval '10 minutes', 36.60, -121.90),
    (club, ev, '42', u_skip, now() - interval '1 minute', 36.61, -121.91);


  -- RC chair: everything live.
  perform set_config('request.jwt.claims', json_build_object('sub', u_rc, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.track_points where event_id = ev;
  ok := n = 2;
  select count(*) into n from public.live_positions where event_id = ev;
  ok := ok and n = 1;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'rc chair sees live positions'::text; end if;

  -- RC on duty (no role): live, and can record starts and finishes.
  perform set_config('request.jwt.claims', json_build_object('sub', u_duty, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.track_points where event_id = ev;
  ok := n = 2;
  select count(*) into n from public.live_positions where event_id = ev;
  ok := ok and n = 1;
  begin
    insert into public.race_starts (club_id, event_id) values (club, ev);
    insert into public.finish_records (club_id, event_id, sail_number) values (club, ev, '42');
  exception when others then ok := false; err := sqlerrm;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || ('rc on duty sees live and records: ' || coalesce(err, '')); end if;

  -- Racing crew: nothing during the race.
  perform set_config('request.jwt.claims', json_build_object('sub', u_crew, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.track_points where event_id = ev;
  ok := n = 0;
  select count(*) into n from public.live_positions where event_id = ev;
  ok := ok and n = 0;
  select count(*) into n from public.delayed_positions(ev);
  ok := ok and n = 0;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'racing crew sees no positions'::text; end if;

  -- Racing skipper: only their own boat's rows (they wrote them).
  perform set_config('request.jwt.claims', json_build_object('sub', u_skip, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.delayed_positions(ev);
  ok := n = 0;
  select count(*) into n from public.track_points where event_id = ev and user_id <> u_skip;
  ok := ok and n = 0;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'racing skipper gets no fleet feed'::text; end if;

  -- Viewer: delayed only.
  perform set_config('request.jwt.claims', json_build_object('sub', u_view, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.track_points where event_id = ev;
  ok := n = 1;
  select count(*) into n from public.live_positions where event_id = ev;
  ok := ok and n = 0;
  select max(recorded_at) into t from public.delayed_positions(ev);
  ok := ok and t is not null and t <= now() - interval '5 minutes';
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'viewer sees 5-minute delayed positions only'::text; end if;

  -- Skipper not racing today watches like a viewer.
  perform set_config('request.jwt.claims', json_build_object('sub', u_idle, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.track_points where event_id = ev;
  execute 'reset role';
  if n = 1 then passed := passed + 1; else failures := failures || format('idle skipper sees delayed (saw %s)', n); end if;

  -- Viewer is read-only.
  perform set_config('request.jwt.claims', json_build_object('sub', u_view, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  ok := true;
  begin
    insert into public.finish_records (club_id, event_id, sail_number) values (club, ev, '7');
    ok := false;
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.track_points (club_id, event_id, boat_key, user_id, recorded_at, lat, lon)
    values (club, ev, 'x', u_view, now(), 0, 0);
    ok := false;
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.chat_messages (club_id, boat_id, author_id, text) values (club, boat, u_view, 'hi');
    ok := false;
  exception when insufficient_privilege then null;
  end;
  select count(*) into n from public.members where club_id = club;
  ok := ok and n = 0;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'viewer cannot write race data or read member directory'::text; end if;

  -- After the race everyone in the club sees full tracks.
  update public.race_events set session_status = 'finalized' where id = ev;
  perform set_config('request.jwt.claims', json_build_object('sub', u_crew, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.track_points where event_id = ev;
  ok := n = 2;
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub', u_view, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.track_points where event_id = ev;
  ok := ok and n = 2;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'full tracks after the race'::text; end if;

  -- Anyone signed in can join as a viewer, with no roles.
  perform set_config('request.jwt.claims', json_build_object('sub', u_new, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.join_club_as_viewer(slug);
    ok := true;
  exception when others then ok := false; err := sqlerrm;
  end;
  execute 'reset role';
  select count(*) into n from public.club_memberships where club_id = club and user_id = u_new and roles = '{}';
  if ok and n = 1 then passed := passed + 1; else failures := failures || ('join as viewer: ' || coalesce(err, '')); end if;

  -- Broadcast topic parsing used by the Realtime policies.
  if private.race_topic_event('race:' || ev || ':positions') = ev
     and private.race_topic_event('race:nope:positions') is null
  then passed := passed + 1; else failures := failures || 'race topic parsing'::text; end if;

  raise exception 'VIEWER TESTS: % passed, % failed%', passed, coalesce(array_length(failures, 1), 0),
    case when array_length(failures, 1) > 0 then E'\n  - ' || array_to_string(failures, E'\n  - ') else '' end;
end
$test$;
