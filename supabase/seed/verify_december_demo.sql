-- Run with psql -v ON_ERROR_STOP=1 after seeding the isolated December stack.
-- Fail on missing joins as well as missing rows. A summary count alone can
-- hide a boat with no skipper or a duplicate result in a different fleet.
do $verify$
declare
  series uuid;
  club uuid;
begin
  select s.id,s.club_id into strict series,club from public.season_series s
    join public.clubs c on c.id=s.club_id
    where c.slug='mpyc' and s.code='demo-december-2026';

  if (select count(*) from public.race_events where series_id=series and is_demo) <> 7
    or (select count(*) from public.race_events where series_id=series and status='completed') <> 3
    then raise exception 'Expected three completed and four upcoming races'; end if;

  if exists (
    select from public.race_events e where e.series_id=series and (
      (select count(*) from public.event_crew_slots s where s.event_id=e.id and s.member_id is not null) <> 4
      or (select count(*) from public.event_crew_slots s where s.event_id=e.id and s.status='confirmed')
        <> case when e.status='completed' then 4 else 3 end
      or (select count(distinct c.boat_id) from public.boat_checkins c
          join public.boats b on b.id=c.boat_id and c.skipper_member_id=b.owner_member_id
          where c.event_id=e.id and c.is_demo and c.skipper_name<>'' and b.race_count=3)
        <> case when e.event_date<='2026-12-13' then 4 else 0 end
    )
  ) then raise exception 'Check crew confirmations, skipper links and race counts'; end if;

  if exists (
    select from public.race_events e where e.series_id=series and e.status='completed' and (
      (select count(distinct f.boat_id) from public.finish_records f
        join public.race_tracks t on t.event_id=e.id and t.boat_key=f.boat_id::text
        where f.event_id=e.id and t.point_count>100) <> 4
      or (select count(*) from public.weather_entries w where w.event_id=e.id) <> 4
      or (select count(*) from public.fleet_broadcasts b where b.event_id=e.id and b.delivery_count=4) <> 4
      or (select count(*) from public.checklist_completions c where c.event_id=e.id
          and c.status='signed_off' and c.boat_name is not null) <> 2
    )
  ) then raise exception 'Incomplete replay, weather, broadcast or checklist data'; end if;

  if (select count(*) from public.maintenance_requests r join public.scheduled_maintenance s
        on s.boat_name=r.boat_name and s.club_id=r.club_id
        where r.club_id=club and r.title like 'Demo · %' and r.estimated_cost>0) <> 4
    then raise exception 'Check maintenance schedules and costs'; end if;
end $verify$;
