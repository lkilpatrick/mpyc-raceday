-- Isolated fixture only. The transaction is rolled back.
begin;
do $test$
declare
  c uuid:=gen_random_uuid(); a uuid:=gen_random_uuid(); applicant uuid:=gen_random_uuid();
  rows jsonb; report jsonb; token text; before_id uuid;
begin
  insert into public.clubs(id,slug,name,short_name) values(c,'test-'||c,'Fixture','Test');
  insert into private.raceday_deployment(club_id) values(c) on conflict(singleton) do update set club_id=c;
  insert into auth.users(id,email,email_confirmed_at,role,aud) values
    (a,a||'@example.invalid',now(),'authenticated','authenticated'),
    (applicant,'lee@example.invalid',now(),'authenticated','authenticated');
  insert into public.club_memberships(club_id,user_id,roles) values(c,a,'{web_admin}');
  insert into public.club_integrations(club_id,provider,config) values(c,'clubspot','{"clubspotClubId":"fixture"}');
  -- Test runner provides a stub Vault view with no production credentials.
  perform set_config('request.jwt.claims',json_build_object('role','authenticated','sub',a)::text,true);
  perform public.set_club_integration_secret(c,'clubspot','test-only');
  rows:='[
    {"id":"A","first_name":"Lee","last_name":"Test","email":"lee@example.invalid","tags":["Board"],"status":"active"},
    {"id":"B","email":"duplicate@example.invalid","first_name":"Sam","status":"active","tags":[]},
    {"id":"C","email":"duplicate@example.invalid","first_name":"Bo","status":"active","tags":[]},
    {"id":"D","email":"d@example.invalid","first_name":"Dee","status":"inactive","tags":[]},
    {"id":"E","email":"","first_name":"No email","status":"active","tags":[]}
  ]';
  if has_function_privilege('authenticated','public.clubspot_roster_config(uuid)','execute')
     or has_function_privilege('anon','public.import_clubspot_roster(uuid,text,jsonb,text,boolean)','execute')
     then raise exception 'client access'; end if;
  begin
    perform public.clubspot_roster_config(applicant);
    raise exception 'applicant can access config';
  exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  execute 'set local role service_role';
  report:=public.import_clubspot_roster(a,'sample',rows,null,true);
  if report->>'preview' is not null then raise exception 'sample token'; end if;
  begin
    perform public.import_clubspot_roster(a,'sample',rows,'invalid',true);
    raise exception 'writable sample';
  exception when raise_exception then
    if sqlerrm <> 'Preview only' then raise; end if;
  end;
  report:=public.import_clubspot_roster(a,'fixture',rows);
  if report->>'newCount'<>'1' or report->>'heldCount'<>'4' then raise exception 'preview counts %',report; end if;
  token:=report->>'preview';
  execute 'reset role';
  if exists(select from public.members where club_id=c) or exists(select from public.server_logs where club_id=c)
    or exists(select from private.clubspot_roster where club_id=c) then raise exception 'preview writes'; end if;
  begin
    perform public.import_clubspot_roster(a,'fixture',jsonb_set(rows,'{0,first_name}','"New"'),token);
    raise exception 'stale token accepted';
  exception when sqlstate 'PT409' then null; end;
  perform public.import_clubspot_roster(a,'fixture',rows,token);
  select id into strict before_id from public.members where club_id=c and user_id is null;
  if exists(select from public.club_memberships where user_id=applicant) then raise exception 'auto role'; end if;
  report:=public.import_clubspot_roster(a,'fixture',rows);
  if report->>'unchangedCount'<>'1' then raise exception 'not idempotent'; end if;
  perform set_config('request.jwt.claims',json_build_object('role','authenticated','sub',a)::text,true);
  execute 'set local role authenticated';
  perform public.assign_club_roles(c,applicant,'{member}');
  execute 'reset role';
  if not exists(select from public.members where id=before_id and user_id=applicant)
     or (select count(*) from public.members where club_id=c)<>1 then raise exception 'link mismatch'; end if;
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  rows:=jsonb_set(rows,'{0,first_name}','"Updated"');
  token:=public.import_clubspot_roster(a,'fixture',rows)->>'preview';
  report:=public.import_clubspot_roster(a,'fixture',rows,token);
  if report->>'updatedCount'<>'1' or not exists(select from public.members where id=before_id
      and first_name='Updated' and user_id=applicant)
    or not exists(select from public.club_memberships where user_id=applicant and roles='{member}')
    then raise exception 'role or profile lost'; end if;
  rows:=jsonb_set(rows,'{0,email}','"other@example.invalid"');
  report:=public.import_clubspot_roster(a,'fixture',rows);
  if report->>'heldCount'<>'5' then raise exception 'email reassignment'; end if;
  if (select count(*) from public.server_logs where club_id=c and kind='member_sync')<>2 then raise exception 'audit'; end if;
end
$test$;
rollback;
