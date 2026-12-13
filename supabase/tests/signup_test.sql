-- Fixture-only transaction. The final exception always rolls back.
do $test$
declare
  club uuid := gen_random_uuid();
  admin_id uuid := gen_random_uuid();
  applicant uuid := gen_random_uuid();
  admin_email text := admin_id::text || '@example.invalid';
  slug text := 'signup-' || club;
begin
  insert into public.clubs(id,slug,name,short_name) values(club,slug,'Approval test','Test');
  insert into private.raceday_deployment(club_id,first_admin_email)
    values(club,admin_email) on conflict(singleton) do update
    set club_id=excluded.club_id,first_admin_email=excluded.first_admin_email;
  insert into auth.users(id,email,email_confirmed_at,aud,role) values
    (admin_id,admin_email,null,'authenticated','authenticated'),
    (applicant,applicant::text||'@example.invalid',now(),'authenticated','authenticated');
  perform set_config('request.jwt.claims',json_build_object('sub',admin_id,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  if public.claim_initial_admin(slug) then raise exception 'unverified owner'; end if;
  execute 'reset role';
  update auth.users set email_confirmed_at=now() where id=admin_id;
  perform set_config('request.jwt.claims',json_build_object('sub',applicant,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  if public.claim_initial_admin(slug) or exists(select from public.my_memberships())
    or exists(select from public.club_accounts(club)) then raise exception 'applicant access'; end if;
  begin
    perform public.assign_club_roles(club,applicant,'{web_admin}');
    raise exception 'self approval';
  exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claims',json_build_object('sub',admin_id,'role','authenticated')::text,true);
  if public.claim_initial_admin('wrong') then raise exception 'wrong club'; end if;
  if not public.claim_initial_admin(slug) then raise exception 'first admin rejected'; end if;
  if public.claim_initial_admin(slug) then raise exception 'repeat claim'; end if;
  if not exists(select from public.club_accounts(club) where account_id=applicant)
    then raise exception 'missing applicant'; end if;
  perform public.assign_club_roles(club,applicant,'{member}');
  perform set_config('request.jwt.claims',json_build_object('sub',applicant,'role','authenticated')::text,true);
  if not exists(select from public.my_memberships() where club_id=club and roles='{member}')
    or exists(select from public.club_accounts(club)) then raise exception 'member access'; end if;
  begin
    perform public.assign_club_roles(club,applicant,'{web_admin}');
    raise exception 'member self promotion';
  exception when insufficient_privilege then null; end;
  perform set_config('request.jwt.claims',json_build_object('sub',admin_id,'role','authenticated')::text,true);
  perform public.assign_club_roles(club,applicant,'{crew}');
  perform set_config('request.jwt.claims',json_build_object('sub',applicant,'role','authenticated')::text,true);
  if not exists(select from public.my_memberships() where club_id=club and roles='{crew}')
    then raise exception 'role missing'; end if;
  perform set_config('request.jwt.claims',json_build_object('sub',admin_id,'role','authenticated')::text,true);
  perform public.assign_club_roles(club,applicant,'{}');
  perform set_config('request.jwt.claims',json_build_object('sub',applicant,'role','authenticated')::text,true);
  if exists(select from public.my_memberships()) then raise exception 'revocation'; end if;
  execute 'reset role';
  update auth.users set raw_app_meta_data='{"raceday_test_device":11}'::jsonb where id=applicant;
  perform set_config('request.jwt.claims',json_build_object('sub',admin_id,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  if exists(select from public.club_accounts(club) where account_id=applicant)
    then raise exception 'simulation applicant listed'; end if;
  begin
    perform public.assign_club_roles(club,applicant,'{rc_chair}');
    raise exception 'simulation access granted';
  exception when insufficient_privilege then null; end;
  raise exception 'SIGNUP TESTS PASSED (rollback)';
end
$test$;
