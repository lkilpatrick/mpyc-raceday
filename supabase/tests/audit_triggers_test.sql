-- Run after migrations in an isolated DB only.
-- Expect: NOTICE  AUDIT TRIGGER TESTS: N passed, 0 failed
begin;
do $test$
declare
  club uuid := gen_random_uuid();
  club2 uuid := gen_random_uuid();
  rc uuid := gen_random_uuid();
  skipper uuid := gen_random_uuid();
  event uuid := gen_random_uuid();
  member_id uuid;
  inc uuid;
  req uuid;
  passed int := 0;
  failures text[] := '{}';
  n int;
  a public.audit_logs;
  before_count int;
begin
  insert into public.clubs(id, slug, name, short_name)
    values (club, 'audit-' || club, 'Audit test', 'AUD'),
           (club2, 'audit2-' || club2, 'Audit test 2', 'AU2');
  insert into auth.users(id, email, role, aud)
    values (rc, rc || '@example.invalid', 'authenticated', 'authenticated'),
           (skipper, skipper || '@example.invalid', 'authenticated', 'authenticated');
  insert into public.club_memberships(club_id, user_id, roles)
    values (club, rc, '{rc_chair}'), (club, skipper, '{skipper}');
  insert into public.members(club_id, user_id, first_name, last_name, email)
    values (club, rc, 'Rita', 'Chair', 'rita@example.invalid') returning id into member_id;

  -- 1. setup by the service role is logged as "system"
  select * into a from public.audit_logs
   where club_id = club and entity_type = 'membership' and entity_id = rc::text;
  if a.id is not null and a.user_name = 'system' and a.user_id is null and a.source = 'db'
     and a.action = 'membership.created' and a.category = 'member' then
    passed := passed + 1; else failures := failures || ('system membership create: ' || coalesce(a.user_name, 'none')); end if;

  -- 2. an RC chair's own change through RLS is logged under their name
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', rc, 'role', 'authenticated', 'email', 'rita@example.invalid')::text, true);
  set local role authenticated;
  insert into public.race_events(id, club_id, name, event_date)
    values (event, club, 'Audit Race', current_date);
  update public.race_events set session_status = 'running' where id = event;
  reset role;
  select * into a from public.audit_logs where club_id = club and action = 'race_event.created';
  if a.user_id = rc and a.user_name = 'Rita Chair' and a.details->>'label' = 'Audit Race' then
    passed := passed + 1; else failures := failures || ('rc create: ' || coalesce(a.user_name, 'none')); end if;
  select * into a from public.audit_logs where club_id = club and action = 'race_event.status_changed';
  if a.details->'changes'->'session_status'->>'to' = 'running'
     and a.details->'changes'->'session_status'->>'from' = 'setup' then
    passed := passed + 1; else failures := failures || 'status change details'; end if;

  -- 3. an update that only touches updated_at is not logged
  select count(*) into before_count from public.audit_logs where club_id = club;
  update public.race_events set updated_at = now() + interval '1 minute' where id = event;
  update public.race_events set name = name where id = event;
  select count(*) into n from public.audit_logs where club_id = club;
  if n = before_count then passed := passed + 1; else failures := failures || 'touch-only update logged'; end if;

  -- 4. member PII changes (an admin edit) are recorded without their values
  perform set_config('request.jwt.claims', '{"role": "service_role"}', true);
  update public.members set email = 'new-secret@example.invalid', last_name = 'Commodore'
   where id = member_id;
  select * into a from public.audit_logs where club_id = club and action = 'member.updated';
  if a.details->'changes'->'email' = '{"changed": true}'::jsonb
     and a.details->'changes'->'last_name'->>'to' = 'Commodore'
     and a.details::text not like '%new-secret%' and a.details::text not like '%rita@%' then
    passed := passed + 1; else failures := failures || ('member PII: ' || coalesce(a.details::text, 'none')); end if;

  -- 5. role grants are their own action
  update public.club_memberships set roles = '{rc_chair,web_admin}' where club_id = club and user_id = skipper;
  select * into a from public.audit_logs where club_id = club and action = 'membership.roles_changed';
  if a.details->'changes'->'roles'->'to' = '["rc_chair", "web_admin"]'::jsonb then
    passed := passed + 1; else failures := failures || 'roles_changed'; end if;

  -- 6. protests, maintenance create/status/delete are logged with demo flag
  insert into public.incidents(club_id, event_id, description, is_demo)
    values (club, event, 'Port/starboard at mark 1', true) returning id into inc;
  update public.incidents set status = 'protest_filed' where id = inc;
  insert into public.maintenance_requests(club_id, title, is_demo)
    values (club, 'Bilge pump dead', true) returning id into req;
  delete from public.maintenance_requests where id = req;
  select count(*) into n from public.audit_logs
   where club_id = club and category in ('incident', 'maintenance')
     and action in ('incident.created', 'incident.status_changed',
                    'maintenance_request.created', 'maintenance_request.deleted')
     and (details->>'is_demo')::boolean;
  if n = 4 then passed := passed + 1; else failures := failures || ('incident/maintenance rows: ' || n); end if;

  -- 7. automated station weather is not logged, manual RC entries are
  insert into public.weather_entries(club_id, source, wind_speed_kts) values (club, 'station', 9);
  insert into public.weather_entries(club_id, source, wind_speed_kts) values (club, 'manual', 12);
  select count(*) into n from public.audit_logs where club_id = club and entity_type = 'weather_entry';
  if n = 1 then passed := passed + 1; else failures := failures || ('weather rows: ' || n); end if;

  -- 8. scheduled maintenance from templates and checklist sign-offs are covered
  insert into public.scheduled_maintenance(club_id, boat_name, title, interval_days)
    values (club, 'Mark Boat', 'Battery and charging check', 30);
  select count(*) into n from public.audit_logs where club_id = club and action = 'scheduled_maintenance.created';
  if n = 1 then passed := passed + 1; else failures := failures || 'scheduled maintenance'; end if;

  -- 9. members cannot read the log; the audit rows are immutable for them
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', skipper, 'role', 'authenticated')::text, true);
  update public.club_memberships set roles = '{skipper}' where club_id = club and user_id = skipper;
  perform set_config('request.jwt.claims', '{"role": "service_role"}', true);
  set local role authenticated;
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', skipper, 'role', 'authenticated')::text, true);
  select count(*) into n from public.audit_logs where club_id = club;
  update public.audit_logs set action = 'forged' where club_id = club;
  delete from public.audit_logs where club_id = club;
  reset role;
  perform set_config('request.jwt.claims', '{"role": "service_role"}', true);
  if n = 0 and not exists (select 1 from public.audit_logs where action = 'forged')
     and exists (select 1 from public.audit_logs where club_id = club) then
    passed := passed + 1; else failures := failures || ('skipper read/tamper: saw ' || n); end if;

  -- 10. deleting a whole club cascades without audit FK errors
  insert into public.boats(club_id, sail_number) values (club2, '1');
  delete from public.clubs where id = club2;
  passed := passed + 1;

  raise notice 'AUDIT TRIGGER TESTS: % passed, % failed %', passed, coalesce(array_length(failures, 1), 0), failures;
end $test$;
rollback;
