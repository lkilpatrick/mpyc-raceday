-- Separate, explicit publication for completed race replays.
create table private.race_replay_publication (
  event_id uuid primary key references public.race_events(id) on delete cascade,
  club_id uuid not null references public.clubs(id) on delete cascade,
  replay jsonb not null
);
alter table private.race_replay_publication enable row level security;
revoke all on private.race_replay_publication from public, anon, authenticated;

create function public.manage_race_replay(p_event uuid, p_enable boolean default null)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  e public.race_events%rowtype;
  first_at timestamptz;
  last_at timestamptz;
  tracks jsonb;
  course_marks jsonb;
  race_season text;
begin
  select ev.* into e from public.race_events ev
    join private.raceday_deployment d on d.club_id=ev.club_id
    where ev.id=p_event and private.is_rc(ev.club_id) for update of ev;
  if not found then raise exception 'Not allowed' using errcode='42501'; end if;

  if p_enable is false then
    delete from private.race_replay_publication where event_id=e.id;
  elsif p_enable then
    if e.status='cancelled' or e.session_status<>'finalized'
      or e.started_at is null or e.finalized_at is null then
      raise exception 'Finalize the race before publishing a replay' using errcode='PT409';
    end if;
    first_at := e.started_at;
    select least(e.finalized_at, first_at+interval '12 hours',
      coalesce(max(f.finished_at), e.finalized_at))
    into last_at from public.finish_records f
    where f.event_id=e.id and f.club_id=e.club_id and f.finished_at>=first_at;

    -- Keep the latest valid sample in each 20-second bucket. Use sequential
    -- aliases scoped to the race rather than publicizing boat or account IDs.
    with samples as (
      select distinct on (p.boat_key,bucket) p.boat_key,bucket,p.lat,p.lon
      from public.track_points p
      left join public.race_tracks t on t.club_id=p.club_id and t.event_id=p.event_id and t.boat_key=p.boat_key
      cross join lateral (select ceil(extract(epoch from p.recorded_at-first_at)/20)::int*20 as bucket) b
      where p.event_id=e.id and p.club_id=e.club_id
        and p.recorded_at between first_at and least(last_at, coalesce(t.finished_at, last_at))
        and p.lat between -90 and 90 and p.lon between -180 and 180
      order by p.boat_key,bucket,p.recorded_at desc,p.id desc
    ), boats as (
      select row_number() over(order by boat_key) as alias,
        jsonb_agg(jsonb_build_array(bucket,round(lat::numeric,6),round(lon::numeric,6)) order by bucket) as points
      from samples group by boat_key
    )
    select jsonb_agg(jsonb_build_object('id',alias,'name','Boat '||alias,'points',points) order by alias)
      into tracks from boats;
    if tracks is null then raise exception 'This race has no recorded positions' using errcode='PT409'; end if;

    select jsonb_agg(jsonb_build_object('code',left(m.code,8),'lat',m.latitude,'lon',m.longitude) order by s.n)
      into course_marks from public.courses c
      cross join lateral jsonb_array_elements(c.sequence) with ordinality s(item,n)
      join public.marks m on m.club_id=c.club_id and m.code=s.item->>'markCode'
      where c.id=e.course_id and c.club_id=e.club_id and m.latitude is not null and m.longitude is not null;
    select left(name,80) into race_season from public.season_series where id=e.series_id and club_id=e.club_id;
    insert into private.race_replay_publication(event_id,club_id,replay)
    values(e.id,e.club_id,jsonb_build_object('id',e.id,'title',left(e.name,90),'date',e.event_date,
      'season',coalesce(race_season,extract(year from e.event_date)::text),
      'marks',coalesce(course_marks,'[]'::jsonb),'boats',tracks,
      'duration',(select max((frame->>0)::int) from jsonb_array_elements(tracks) boat
        cross join lateral jsonb_array_elements(boat->'points') frame)))
    on conflict(event_id) do update set replay=excluded.replay;
  end if;
  return exists(select from private.race_replay_publication where event_id=e.id);
end $$;
revoke all on function public.manage_race_replay(uuid,boolean) from public,anon;
grant execute on function public.manage_race_replay(uuid,boolean) to authenticated;

-- A catalog request carries only labels. A specific ID returns only a public
-- snapshot. If an event is reopened, it is withdrawn until it is published again.
create function private.revoke_reopened_replay() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  if new.status='cancelled' or new.session_status<>'finalized' then
    delete from private.race_replay_publication where event_id=new.id;
  end if;
  return new;
end $$;
revoke all on function private.revoke_reopened_replay() from public,anon,authenticated;
create trigger revoke_reopened_replay after update of status,session_status on public.race_events
for each row execute function private.revoke_reopened_replay();

create function public.public_race_replays(p_event uuid default null)
returns jsonb language sql stable security definer set search_path = '' as $$
  select case when p_event is null then coalesce(
    jsonb_agg(r.replay - 'boats' - 'marks' order by r.replay->>'date' desc, r.event_id),'[]'::jsonb)
    else (jsonb_agg(r.replay)->0) end
  from private.race_replay_publication r
  join private.raceday_deployment d on d.club_id=r.club_id
  join public.clubs c on c.id=d.club_id and c.is_active
  where p_event is null or r.event_id=p_event
$$;
revoke all on function public.public_race_replays(uuid) from public;
grant execute on function public.public_race_replays(uuid) to anon,authenticated;
