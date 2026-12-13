-- Run on the local December demo database. Fixture mutations roll back.
begin;
do $test$
declare
  demo uuid;
  admin_id uuid;
  club uuid;
  payload jsonb;
begin
  select e.id,e.club_id into strict demo,club from public.race_events e
    join public.season_series s on s.id=e.series_id
    where s.code='demo-december-2026' and e.event_date='2026-12-02';
  select user_id into strict admin_id from public.club_memberships
    where club_id=club and 'web_admin'=any(roles);
  if public.public_race_replays(demo) is not null then raise exception 'Unpublished race visible'; end if;
  if has_table_privilege('anon','private.race_replay_publication','select')
    or has_function_privilege('anon','public.manage_race_replay(uuid,boolean)','execute')
    then raise exception 'Anonymous publication access'; end if;
  execute 'set local role anon';
  if public.public_race_replays(demo) is not null then raise exception 'Unpublished race visible to guest'; end if;
  execute 'reset role';

  perform set_config('request.jwt.claims',json_build_object('sub',gen_random_uuid(),'role','authenticated')::text,true);
  execute 'set local role authenticated';
  begin
    perform public.manage_race_replay(demo,true);
    raise exception 'Unapproved account could publish';
  exception when insufficient_privilege then null; end;
  execute 'reset role';

  perform set_config('request.jwt.claims',json_build_object('sub',admin_id,'role','authenticated')::text,true);
  execute 'set local role authenticated';
  if not public.manage_race_replay(demo,true) then raise exception 'Publication failed'; end if;
  execute 'set local role anon';
  payload := public.public_race_replays(demo);
  if payload is null or jsonb_array_length(payload->'boats')<>4
    or payload::text like '%DEMO-%' or payload::text like '%Sea Glass%'
    or not exists(select from jsonb_array_elements(public.public_race_replays()) r where r->>'id'=demo::text and not (r ? 'boats'))
    then raise exception 'Unexpected public payload'; end if;
  execute 'set local role authenticated';
  if public.manage_race_replay(demo,false) then raise exception 'Unpublish failed'; end if;
  if public.public_race_replays(demo) is not null then raise exception 'Unpublished payload still available'; end if;
  perform public.manage_race_replay(demo,true);
  update public.race_events set session_status='review' where id=demo;
  if public.public_race_replays(demo) is not null then raise exception 'Reopened race still available'; end if;
  begin
    perform public.manage_race_replay(demo,true);
    raise exception 'Reopened race could publish';
  exception when sqlstate 'PT409' then null; end;
end $test$;
rollback;
