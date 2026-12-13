-- Run after migrations in an isolated DB only.
-- Expect: NOTICE  RACE ABANDONMENT TESTS: N passed, 0 failed
begin;
do $test$
declare
  club uuid := gen_random_uuid();
  event uuid := gen_random_uuid();
  rc uuid := gen_random_uuid();
  racer uuid := gen_random_uuid();
  start_ok uuid := gen_random_uuid();
  start_recall uuid := gen_random_uuid();
  start_ap uuid := gen_random_uuid();
  start_n uuid := gen_random_uuid();
  checkin uuid;
  passed int := 0;
  failures text[] := '{}';
  v record;
  sid uuid;
begin
  insert into public.clubs(id, slug, name, short_name) values (club, 'abandon-' || club, 'Abandon test', 'TEST');
  insert into auth.users(id, email, role, aud)
    values (rc, rc || '@example.invalid', 'authenticated', 'authenticated'),
           (racer, racer || '@example.invalid', 'authenticated', 'authenticated');
  insert into public.club_memberships(club_id, user_id, roles)
    values (club, rc, '{rc_chair}'), (club, racer, '{skipper}');
  insert into public.race_events(id, club_id, name, event_date, session_status)
    values (event, club, 'Test race', current_date, 'running');
  insert into public.race_starts(id, club_id, event_id, start_at)
    values (start_ok, club, event, now()), (start_recall, club, event, now()),
           (start_ap, club, event, now()), (start_n, club, event, now());
  update public.race_starts set is_general_recall = true where id = start_recall;
  update public.race_starts set is_postponed = true where id = start_ap;
  update public.race_starts set is_abandoned = true where id = start_n;
  insert into public.boat_checkins(club_id, event_id, sail_number) values (club, event, '101')
    returning id into checkin;

  -- 1. new starts are not abandoned
  if (select is_abandoned from public.race_starts where id = start_ok) = false then
    passed := passed + 1; else failures := failures || 'is_abandoned default'; end if;

  -- 2. finishes on an open start are taken
  insert into public.finish_records(club_id, event_id, race_start_id, sail_number, finished_at)
    values (club, event, start_ok, '101', now());
  passed := passed + 1;

  -- 3. recalled, postponed and abandoned starts refuse finishes
  foreach sid in array array[start_recall, start_ap, start_n] loop
    begin
      insert into public.finish_records(club_id, event_id, race_start_id, sail_number)
        values (club, event, sid, '202');
      failures := failures || ('finish accepted on void start ' || sid);
    exception when check_violation then passed := passed + 1; end;
  end loop;

  -- 4. an abandoned race refuses finishes on any start
  update public.race_events set session_status = 'abandoned', abandoned_at = now(),
    abandoned_reason = 'Too little wind' where id = event;
  begin
    insert into public.finish_records(club_id, event_id, race_start_id, sail_number)
      values (club, event, start_ok, '303');
    failures := failures || 'finish accepted on abandoned race';
  exception when check_violation then passed := passed + 1; end;

  -- 5. finishes already recorded can still be corrected or removed
  update public.finish_records set position = 1 where event_id = event;
  delete from public.finish_records where event_id = event and sail_number = 'nobody';
  passed := passed + 1;

  -- 6. a late start write (another phone) cannot set it running again
  update public.race_events set session_status = 'running', started_at = now() + interval '1 hour',
    start_method = 'manual', race_start_id = start_ok where id = event;
  select session_status, started_at, race_start_id into v from public.race_events where id = event;
  if v.session_status = 'abandoned' and v.started_at is null and v.race_start_id is null then
    passed := passed + 1;
  else failures := failures || ('late start reopened race: ' || v::text); end if;

  -- 7. other edits to an abandoned race still save
  update public.race_events set notes = 'note' where id = event;
  if (select notes from public.race_events where id = event) = 'note' then
    passed := passed + 1; else failures := failures || 'notes edit lost'; end if;

  -- 8. undo abandon (clears abandoned_at) reopens it
  update public.race_events set session_status = 'scoring', abandoned_at = null,
    abandoned_reason = null where id = event;
  if (select session_status from public.race_events where id = event) = 'scoring' then
    passed := passed + 1; else failures := failures || 'undo abandon blocked'; end if;

  -- 9. a skipper cannot reset the race
  perform set_config('request.jwt.claims', json_build_object('sub', racer, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.reset_race_event(event);
    failures := failures || 'skipper reset the race';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';

  -- 10. anon cannot call it at all
  execute 'set local role anon';
  begin
    perform public.reset_race_event(event);
    failures := failures || 'anon reset the race';
  exception when insufficient_privilege then passed := passed + 1; end;
  execute 'reset role';

  -- 11. the RC resets to a clean setup, keeping check-ins
  update public.race_events set session_status = 'abandoned', abandoned_at = now(),
    started_at = now(), race_start_id = start_ok, start_method = 'manual' where id = event;
  insert into public.fleet_broadcasts(club_id, event_id, message, is_demo) values (club, event, 'RACE ABANDONED', true);
  insert into public.fleet_notifications(club_id, event_id, type, message) values (club, event, 'individual_recall', 'X');
  insert into public.live_positions(club_id, event_id, boat_key, lat, lon) values (club, event, 'b1', 36, -121);
  insert into public.track_points(club_id, event_id, boat_key, recorded_at, lat, lon) values (club, event, 'b1', now(), 36, -121);
  perform set_config('request.jwt.claims', json_build_object('sub', rc, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  perform public.reset_race_event(event);
  execute 'reset role';
  select * into v from public.race_events where id = event;
  if v.session_status = 'setup' and v.started_at is null and v.race_start_id is null
     and v.start_method is null and v.abandoned_at is null and v.finalized_at is null
     and not v.checkins_closed then
    passed := passed + 1; else failures := failures || ('reset left session: ' || v.session_status); end if;
  if not exists (select from public.race_starts where event_id = event)
     and not exists (select from public.finish_records where event_id = event)
     and not exists (select from public.fleet_broadcasts where event_id = event)
     and not exists (select from public.fleet_notifications where event_id = event)
     and not exists (select from public.live_positions where event_id = event)
     and not exists (select from public.track_points where event_id = event) then
    passed := passed + 1; else failures := failures || 'reset left race data'; end if;
  if exists (select from public.boat_checkins where id = checkin) then
    passed := passed + 1; else failures := failures || 'reset removed check-ins'; end if;

  -- 12. ...or clears check-ins too when asked
  execute 'set local role authenticated';
  perform public.reset_race_event(event, true);
  execute 'reset role';
  if not exists (select from public.boat_checkins where event_id = event) then
    passed := passed + 1; else failures := failures || 'check-ins not cleared'; end if;

  -- 13. after a reset the race can start again
  update public.race_events set session_status = 'running', started_at = now() where id = event;
  if (select session_status from public.race_events where id = event) = 'running' then
    passed := passed + 1; else failures := failures || 'cannot start after reset'; end if;

  if array_length(failures, 1) > 0 then
    raise exception 'RACE ABANDONMENT TESTS: % passed, % failed%', passed, array_length(failures, 1),
      E'\n  - ' || array_to_string(failures, E'\n  - ');
  end if;
  raise notice 'RACE ABANDONMENT TESTS: % passed, 0 failed', passed;
end
$test$;
rollback;
