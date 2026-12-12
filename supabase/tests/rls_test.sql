-- ════════════════════════════════════════════════════════════════════
-- Row Level Security tests, one per role.
--
-- Runs as a single DO block: builds two clubs and a user per role,
-- impersonates each user (role "authenticated" + JWT sub claim), checks
-- what they can and can't do, then ALWAYS raises at the end so every
-- fixture row is rolled back. Read the final message:
--     RLS TESTS: <n> passed, 0 failed
-- Any failure is listed by name.
--
-- Run: psql "$SUPABASE_DB_URL" -f supabase/tests/rls_test.sql
--      (or paste into the SQL editor / Supabase MCP execute_sql)
-- ════════════════════════════════════════════════════════════════════
do $test$
declare
  club_a uuid := gen_random_uuid();
  club_b uuid := gen_random_uuid();
  u_admin   uuid := gen_random_uuid();
  u_board   uuid := gen_random_uuid();
  u_rc      uuid := gen_random_uuid();
  u_skipper uuid := gen_random_uuid();
  u_crew    uuid := gen_random_uuid();
  u_outsider uuid := gen_random_uuid();
  m_crew uuid := gen_random_uuid();
  m_skipper uuid := gen_random_uuid();
  ev_a uuid := gen_random_uuid();
  slot_crew uuid := gen_random_uuid();
  boat_a uuid := gen_random_uuid();
  passed int := 0;
  failures text[] := '{}';
  n int;
  ok boolean;
  err text;
begin
  -- ── fixtures (as owner, RLS bypassed) ─────────────────────────────
  insert into auth.users (id, email, aud, role)
  select u, 'rls-' || u || '@test.invalid', 'authenticated', 'authenticated'
  from unnest(array[u_admin, u_board, u_rc, u_skipper, u_crew, u_outsider]) u;

  insert into public.clubs (id, slug, name, short_name) values
    (club_a, 'rls-a-' || substr(club_a::text, 1, 8), 'Club A', 'A'),
    (club_b, 'rls-b-' || substr(club_b::text, 1, 8), 'Club B', 'B');

  insert into public.club_memberships (club_id, user_id, roles) values
    (club_a, u_admin,   '{web_admin}'),
    (club_a, u_board,   '{club_board}'),
    (club_a, u_rc,      '{rc_chair}'),
    (club_a, u_skipper, '{skipper}'),
    (club_a, u_crew,    '{crew}'),
    (club_b, u_outsider,'{web_admin}');

  insert into public.members (id, club_id, user_id, first_name, last_name) values
    (m_crew, club_a, u_crew, 'Casey', 'Crew'),
    (m_skipper, club_a, u_skipper, 'Sam', 'Skipper');

  insert into public.courses (club_id, course_number, name) values (club_a, '1', 'Course 1'), (club_b, '1', 'B Course 1');
  insert into public.boats (id, club_id, sail_number, boat_name) values (boat_a, club_a, '123', 'Test Boat');
  insert into public.race_events (id, club_id, name, event_date) values (ev_a, club_a, 'Test Race', current_date);
  insert into public.event_crew_slots (id, club_id, event_id, role, member_id) values (slot_crew, club_a, ev_a, 'pro', m_crew);
  insert into public.incidents (club_id, event_id, description, reported_by) values (club_a, ev_a, 'fixture', u_rc);
  insert into public.push_tokens (token, user_id, club_id) values ('tok-skipper-' || u_skipper, u_skipper, club_a);
  insert into public.club_integrations (club_id, provider, config) values (club_a, 'clubspot', '{"clubspotClubId":"x"}');

  -- ── helpers as inline blocks ──────────────────────────────────────
  -- act(uid): impersonate; done(): back to owner.
  -- Each check sets ok, then we record pass/fail.

  -- 1. crew reads own club's courses, not another club's
  perform set_config('request.jwt.claims', json_build_object('sub', u_crew, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.courses;
  execute 'reset role';
  if n = 1 then passed := passed + 1; else failures := failures || format('crew sees only own club courses (saw %s)', n); end if;

  -- 2. crew cannot create a course
  perform set_config('request.jwt.claims', json_build_object('sub', u_crew, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.courses (club_id, course_number, name) values (club_a, '99', 'nope');
    ok := false;
  exception when insufficient_privilege then ok := true;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'crew cannot insert course'::text; end if;

  -- 3. RC chair can create a course in own club, not in club B
  perform set_config('request.jwt.claims', json_build_object('sub', u_rc, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.courses (club_id, course_number, name) values (club_a, '98', 'rc course');
    ok := true;
  exception when others then ok := false; err := sqlerrm;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || ('rc can insert course: ' || coalesce(err, '')); end if;

  perform set_config('request.jwt.claims', json_build_object('sub', u_rc, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.courses (club_id, course_number, name) values (club_b, '97', 'cross-club');
    ok := false;
  exception when insufficient_privilege then ok := true;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'rc cannot insert course in another club'::text; end if;

  -- 4. crew cannot grant themselves roles
  perform set_config('request.jwt.claims', json_build_object('sub', u_crew, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.club_memberships set roles = '{web_admin}' where user_id = u_crew;
  get diagnostics n = row_count;
  execute 'reset role';
  if n = 0 then passed := passed + 1; else failures := failures || 'crew cannot change own roles'::text; end if;

  -- 5a. crew can edit own profile fields
  perform set_config('request.jwt.claims', json_build_object('sub', u_crew, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    update public.members set emergency_contact_name = 'Pat', emergency_contact_phone = '555' where id = m_crew;
    get diagnostics n = row_count;
    ok := (n = 1);
  exception when others then ok := false; err := sqlerrm;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || ('crew can edit own emergency contact: ' || coalesce(err, '')); end if;

  -- 5b. crew cannot edit protected fields on own row
  perform set_config('request.jwt.claims', json_build_object('sub', u_crew, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    update public.members set member_number = 'HACK' where id = m_crew;
    ok := false;
  exception when insufficient_privilege then ok := true;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'crew cannot edit protected member fields'::text; end if;

  -- 5c. crew cannot edit someone else's member row
  perform set_config('request.jwt.claims', json_build_object('sub', u_crew, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.members set app_mode = 'x' where id = m_skipper;
  get diagnostics n = row_count;
  execute 'reset role';
  if n = 0 then passed := passed + 1; else failures := failures || 'crew cannot edit other member'::text; end if;

  -- 6. web admin can change roles in own club
  perform set_config('request.jwt.claims', json_build_object('sub', u_admin, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.club_memberships set roles = '{crew,skipper}' where club_id = club_a and user_id = u_crew;
  get diagnostics n = row_count;
  update public.club_memberships set roles = '{crew}' where club_id = club_a and user_id = u_crew;
  execute 'reset role';
  if n = 1 then passed := passed + 1; else failures := failures || 'admin can change roles'::text; end if;

  -- 7. admin of club B sees nothing of club A
  perform set_config('request.jwt.claims', json_build_object('sub', u_outsider, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.members where club_id = club_a;
  execute 'reset role';
  if n = 0 then passed := passed + 1; else failures := failures || 'other club admin cannot see members'::text; end if;

  perform set_config('request.jwt.claims', json_build_object('sub', u_outsider, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  update public.club_memberships set roles = '{crew}' where club_id = club_a;
  get diagnostics n = row_count;
  execute 'reset role';
  if n = 0 then passed := passed + 1; else failures := failures || 'other club admin cannot change club A roles'::text; end if;

  -- 8. incidents: crew can't read, skipper can, skipper files as self only
  perform set_config('request.jwt.claims', json_build_object('sub', u_crew, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.incidents;
  execute 'reset role';
  if n = 0 then passed := passed + 1; else failures := failures || 'crew cannot read incidents'::text; end if;

  perform set_config('request.jwt.claims', json_build_object('sub', u_skipper, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.incidents;
  execute 'reset role';
  if n = 1 then passed := passed + 1; else failures := failures || 'skipper can read incidents'::text; end if;

  perform set_config('request.jwt.claims', json_build_object('sub', u_skipper, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.incidents (club_id, description, reported_by) values (club_a, 'spoof', u_rc);
    ok := false;
  exception when insufficient_privilege then ok := true;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'skipper cannot file incident as someone else'::text; end if;

  -- 9. crew slot responses only by the assigned member
  perform set_config('request.jwt.claims', json_build_object('sub', u_skipper, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.respond_to_crew_slot(slot_crew, 'confirmed');
    ok := false;
  exception when insufficient_privilege then ok := true;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'skipper cannot answer crew''s slot'::text; end if;

  perform set_config('request.jwt.claims', json_build_object('sub', u_crew, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.respond_to_crew_slot(slot_crew, 'confirmed');
    ok := true;
  exception when others then ok := false; err := sqlerrm;
  end;
  execute 'reset role';
  select (status = 'confirmed') into ok from public.event_crew_slots where id = slot_crew;
  if ok then passed := passed + 1; else failures := failures || ('crew can confirm own slot: ' || coalesce(err, '')); end if;

  -- 10. push tokens are private
  perform set_config('request.jwt.claims', json_build_object('sub', u_crew, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.push_tokens;
  execute 'reset role';
  if n = 0 then passed := passed + 1; else failures := failures || 'crew cannot read others'' push tokens'::text; end if;

  -- 11. integrations: RC can't see, admin can, secrets never readable by users
  perform set_config('request.jwt.claims', json_build_object('sub', u_rc, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.club_integrations;
  execute 'reset role';
  if n = 0 then passed := passed + 1; else failures := failures || 'rc cannot read integrations'::text; end if;

  perform set_config('request.jwt.claims', json_build_object('sub', u_admin, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.club_integrations;
  begin
    perform private.get_club_integration_secret(club_a, 'clubspot');
    ok := false;
  exception when insufficient_privilege then ok := true;
  end;
  execute 'reset role';
  if n = 1 then passed := passed + 1; else failures := failures || 'admin can read integrations'::text; end if;
  if ok then passed := passed + 1; else failures := failures || 'admin cannot read integration secret'::text; end if;

  perform set_config('request.jwt.claims', json_build_object('sub', u_rc, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    perform public.set_club_integration_secret(club_a, 'clubspot', 'nope');
    ok := false;
  exception when insufficient_privilege then ok := true;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'rc cannot set integration secret'::text; end if;

  -- 12. anonymous role has no table access
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  execute 'set local role anon';
  begin
    select count(*) into n from public.courses;
    ok := false;
  exception when insufficient_privilege then ok := true;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'anon cannot read courses'::text; end if;

  -- 13. audit log: crew appends as self, can't read; board reads
  perform set_config('request.jwt.claims', json_build_object('sub', u_crew, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.audit_logs (club_id, user_id, action) values (club_a, u_crew, 'test');
    ok := true;
  exception when others then ok := false; err := sqlerrm;
  end;
  select count(*) into n from public.audit_logs;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || ('crew can append audit log: ' || coalesce(err, '')); end if;
  if n = 0 then passed := passed + 1; else failures := failures || 'crew cannot read audit log'::text; end if;

  perform set_config('request.jwt.claims', json_build_object('sub', u_board, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.audit_logs;
  execute 'reset role';
  if n = 1 then passed := passed + 1; else failures := failures || 'board can read audit log'::text; end if;

  -- 14. GPS: crew writes own points, not someone else's
  perform set_config('request.jwt.claims', json_build_object('sub', u_crew, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.track_points (club_id, event_id, boat_key, user_id, recorded_at, lat, lon)
    values (club_a, ev_a, '123', u_crew, now(), 36.6, -121.9);
    ok := true;
  exception when others then ok := false; err := sqlerrm;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || ('crew can write own track points: ' || coalesce(err, '')); end if;

  perform set_config('request.jwt.claims', json_build_object('sub', u_crew, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.track_points (club_id, event_id, boat_key, user_id, recorded_at, lat, lon)
    values (club_a, ev_a, '123', u_skipper, now(), 36.6, -121.9);
    ok := false;
  exception when insufficient_privilege then ok := true;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'crew cannot write points as someone else'::text; end if;

  -- 15. finish records: skipper can't write, RC can
  perform set_config('request.jwt.claims', json_build_object('sub', u_skipper, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.finish_records (club_id, event_id, sail_number) values (club_a, ev_a, '123');
    ok := false;
  exception when insufficient_privilege then ok := true;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'skipper cannot record finishes'::text; end if;

  perform set_config('request.jwt.claims', json_build_object('sub', u_rc, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.finish_records (club_id, event_id, sail_number, score_code) values (club_a, ev_a, '123', 'ocs');
    ok := true;
  exception when others then ok := false; err := sqlerrm;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || ('rc can record finishes: ' || coalesce(err, '')); end if;

  -- 16. skipper can check a boat in; crew can't
  perform set_config('request.jwt.claims', json_build_object('sub', u_skipper, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.boat_checkins (club_id, event_id, boat_id, sail_number, checked_in_by, checkin_method)
    values (club_a, ev_a, boat_a, '123', u_skipper, 'self');
    ok := true;
  exception when others then ok := false; err := sqlerrm;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || ('skipper can self check-in: ' || coalesce(err, '')); end if;

  perform set_config('request.jwt.claims', json_build_object('sub', u_crew, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.boat_checkins (club_id, event_id, sail_number) values (club_a, ev_a, '456');
    ok := false;
  exception when insufficient_privilege then ok := true;
  end;
  execute 'reset role';
  if ok then passed := passed + 1; else failures := failures || 'crew cannot check boats in'::text; end if;

  -- ── report and roll everything back ───────────────────────────────
  raise exception 'RLS TESTS: % passed, % failed%', passed, coalesce(array_length(failures, 1), 0),
    case when coalesce(array_length(failures, 1), 0) > 0
         then E'\n  FAIL: ' || array_to_string(failures, E'\n  FAIL: ') else '' end;
end
$test$;
