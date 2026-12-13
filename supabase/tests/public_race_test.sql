-- Run after migrations in an isolated DB only.
begin;
do $test$
declare
  club uuid:=gen_random_uuid();
  event uuid:=gen_random_uuid();
  actor uuid:=gen_random_uuid();
  result jsonb;
begin
  insert into public.clubs(id,slug,name,short_name) values(club,'watch-'||club,'Watch test','TEST');
  insert into private.raceday_deployment(club_id) values(club)
    on conflict(singleton) do update set club_id=excluded.club_id;
  insert into auth.users(id,email,role,aud) values(actor,actor||'@example.invalid','authenticated','authenticated');
  insert into public.club_memberships(club_id,user_id,roles) values(club,actor,'{member}');
  insert into public.race_events(id,club_id,name,event_date) values(event,club,'Test race',current_date);
  perform set_config('request.jwt.claims',json_build_object('sub',actor,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  begin
    perform public.manage_race_broadcast(event,true);
    raise exception 'Member can start a broadcast';
  exception when insufficient_privilege then null; end;
  execute 'reset role';
  update public.club_memberships set roles='{rc_chair}' where user_id=actor;
  execute 'set local role authenticated';
  if public.manage_race_broadcast(event) then raise exception 'Default on'; end if;
  perform public.manage_race_broadcast(event,true);
  execute 'reset role';
  -- Advance the fixture relative to the database clock, without a public time override.
  update private.race_broadcast set enabled_at=statement_timestamp()-interval '15 minutes' where event_id=event;
  insert into public.track_points(club_id,event_id,boat_key,user_id,recorded_at,lat,lon,received_at)
    values(club,event,'secret-key',actor,statement_timestamp()-interval '6 minutes',36,-121,statement_timestamp()-interval '6 minutes');
  if exists(select from public.track_points where event_id=event and received_at<statement_timestamp()) then
    raise exception 'client controls receipt time'; end if;
  alter table public.track_points disable trigger stamp_track_receipt;
  update public.track_points set received_at=statement_timestamp()-interval '5 minutes' where event_id=event;
  alter table public.track_points enable trigger stamp_track_receipt;
  insert into public.track_points(club_id,event_id,boat_key,user_id,recorded_at,lat,lon)
    values(club,event,'secret-key',actor,statement_timestamp()-interval '5 minutes 1 second',37,-121),
          (club,event,'new-boat',actor,statement_timestamp(),38,-121);
  execute 'set local role anon';
  if has_table_privilege('public.track_points','select') then raise exception 'raw reads'; end if;
  begin
    perform public.manage_race_broadcast(event,false);
    raise exception 'anon can stop broadcast';
  exception when insufficient_privilege then null; end;
  result:=public.public_race_display();
  if result is null or jsonb_array_length(result->'boats')<>1 or
     jsonb_array_length(result#>'{boats,0,trail}')<>1 or
     result#>>'{boats,0,lat}'<>'36' or result::text like '%secret-key%' or
     result::text like '%'||actor||'%' then raise exception 'unexpected frame %',result; end if;
  execute 'reset role';
  execute 'set local role authenticated';
  perform public.manage_race_broadcast(event,false);
  execute 'reset role';
  if public.public_race_display() is not null then raise exception 'Stop failed'; end if;
end
$test$;
rollback;
