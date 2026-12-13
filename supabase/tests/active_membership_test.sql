-- Isolated fixture. Exercise real RLS, role approval and revocation with a
-- still-valid Auth session. Run after all migrations in a disposable database.
begin;
do $test$
declare
  c uuid := gen_random_uuid();
  owner_id uuid := gen_random_uuid();
  person uuid := gen_random_uuid();
  profile uuid := gen_random_uuid();
  ev uuid := gen_random_uuid();
  slot uuid := gen_random_uuid();
  assignment uuid := gen_random_uuid();
  admin_claims text := json_build_object('role','authenticated','sub',owner_id)::text;
  claims text := json_build_object('role','authenticated','sub',person)::text;
  r public.app_role;
begin
  insert into public.clubs(id,slug,name,short_name,timezone) values(c,'rbac-'||c,'Test','Test','UTC');
  insert into private.raceday_deployment(club_id) values(c)
    on conflict(singleton) do update set club_id=excluded.club_id;
  insert into auth.users(id,email,email_confirmed_at,aud,role)
    select u,u||'@example.invalid',now(),'authenticated','authenticated'
    from unnest(array[owner_id,person]) u;
  insert into public.members(id,club_id,user_id) values(profile,c,person),(gen_random_uuid(),c,owner_id);
  insert into public.club_memberships(club_id,user_id,roles) values(c,owner_id,'{web_admin}');
  insert into public.race_events(id,club_id,name,event_date,session_status)
    values(ev,c,'Test race',(now() at time zone 'UTC')::date,'running');
  execute 'set local role authenticated';
  foreach r in array enum_range(null::public.app_role) loop
    perform set_config('request.jwt.claims',admin_claims,true);
    perform public.assign_club_roles(c,person,array[r]);
    perform set_config('request.jwt.claims',claims,true);
    if not exists(select from public.my_memberships() where club_id=c and roles=array[r])
      or private.is_web_admin(c) is distinct from (r='web_admin')
      or private.is_rc(c) is distinct from (r in ('web_admin','rc_chair'))
      or private.is_board(c) is distinct from (r in ('web_admin','club_board'))
      or private.is_rc_or_skipper(c) is distinct from (r in ('web_admin','rc_chair','skipper'))
      or private.is_participant(c) is distinct from (r not in ('club_board','member'))
      or exists(select from public.club_accounts(c)) is distinct from (r='web_admin')
      or exists(select from public.members where user_id=owner_id) is distinct from (r<>'member')
    then raise exception 'Unexpected access for %',r; end if;

    begin
      insert into public.race_starts(club_id,event_id) values(c,ev);
      if r not in ('web_admin','rc_chair') then raise exception 'Started race as %',r; end if;
      delete from public.race_starts where event_id=ev;
    exception when insufficient_privilege then
      if r in ('web_admin','rc_chair') then raise; end if;
    end;
    begin
      perform public.assign_club_roles(c,person,'{web_admin}');
      raise exception 'Self assignment as %',r;
    exception when insufficient_privilege then null; end;
  end loop;

  perform set_config('request.jwt.claims',admin_claims,true);
  begin
    update public.members set is_active=false where user_id=owner_id;
    raise exception 'Disabled own admin';
  exception when insufficient_privilege then null; end;
  perform public.assign_club_roles(c,person,'{web_admin}');
  insert into public.event_crew_slots(id,club_id,event_id,role,member_id) values(slot,c,ev,'pro',profile);
  insert into public.boat_crew_assignments(id,club_id,event_id,crew_user_id) values(assignment,c,ev,person);
  update public.members set is_active=false where id=profile;
  perform set_config('request.jwt.claims',claims,true);
  if exists(select from public.my_memberships()) or private.is_web_admin(c)
    or exists(select from public.members where club_id=c) or private.on_rc_duty(ev)
    or private.on_rc_duty_today(c) or exists(select from public.club_accounts(c))
  then raise exception 'Disabled account retained privileges'; end if;
  execute 'reset role';
  begin
    perform public.clubspot_roster_config(person);
    raise exception 'Disabled admin retained Clubspot';
  exception when insufficient_privilege then null; end;

  execute 'set local role authenticated';
  perform set_config('request.jwt.claims',admin_claims,true);
  update public.members set is_active=true where id=profile;
  perform set_config('request.jwt.claims',claims,true);
  if not private.is_web_admin(c) then raise exception 'Reactivation failed'; end if;
  perform set_config('request.jwt.claims',admin_claims,true);
  perform public.assign_club_roles(c,person,'{member}');
  perform set_config('request.jwt.claims',claims,true);
  if not private.on_rc_duty(ev) or not private.on_rc_duty_today(c) then raise exception 'No duty'; end if;
  perform set_config('request.jwt.claims',admin_claims,true);
  perform public.assign_club_roles(c,person,'{}');
  perform set_config('request.jwt.claims',claims,true);
  if private.is_rc_for_event(ev) or private.is_participant(c) then raise exception 'Stale duty'; end if;
  begin
    insert into public.race_starts(club_id,event_id) values(c,ev);
    raise exception 'Revoked user started race';
  exception when insufficient_privilege then null; end;
  begin
    perform public.respond_to_crew_slot(slot,'confirmed');
    raise exception 'Revoked user confirmed slot';
  exception when insufficient_privilege then null; end;
  begin
    perform public.respond_to_boat_crew_assignment(assignment,'confirmed');
    raise exception 'Revoked user confirmed assignment';
  exception when insufficient_privilege then null; end;

  perform set_config('request.jwt.claims',admin_claims,true);
  perform public.assign_club_roles(c,person,'{crew}');
  update public.members set user_id=null where id=profile;
  if exists(select from public.club_memberships where user_id=person) then raise exception 'Unlink'; end if;
  perform public.assign_club_roles(c,person,'{crew}');
  delete from public.members where user_id=person;
  if exists(select from public.club_memberships where user_id=person) then raise exception 'Delete'; end if;
end $test$;
rollback;
