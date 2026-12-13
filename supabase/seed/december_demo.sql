-- Apply only to a disposable local stack after mpyc_courses.sql.
-- The local runbook enables the session setting before loading this file.
begin;

do $demo$
declare
  club uuid;
  series uuid;
begin
  if current_setting('raceday.local_demo', true) is distinct from 'on' then
    raise exception 'December fixtures require an explicitly enabled local demo session';
  end if;
  select id into strict club from public.clubs where slug='mpyc';
  insert into public.season_series(club_id,code,name,start_date,end_date,color)
  values(club,'demo-december-2026','December 2026 Demo Series','2026-12-01','2026-12-31','#2563EB')
  on conflict(club_id,code) do update set name=excluded.name returning id into series;

  insert into public.members(id,club_id,first_name,last_name,membership_status,notifications_enabled)
  select md5(club||':demo-member:'||i)::uuid,club,'Demo',name,'active',false
  from unnest(array['Taylor','Morgan','Reed','Cameron']) with ordinality as m(name,i)
  on conflict(id) do nothing;

  insert into public.boats(id,club_id,sail_number,boat_name,boat_class,fleet_id,owner_member_id)
  select md5(club||':demo-boat:'||i)::uuid,club,'DEMO-'||i,b.name,f.name,f.id,
    md5(club||':demo-member:'||i)::uuid
  from unnest(array['Sea Glass','Tide Line','Blue Heron','Windward']) with ordinality as b(name,i)
  join public.fleets f on f.club_id=club and f.code=case when i<=2 then 'santana22' else 'shields' end
  on conflict(id) do nothing;

  insert into public.race_events(id,club_id,series_id,name,event_date,start_time,status,
      session_status,course_id,location,description,started_at,finalized_at,is_demo)
  select md5(club||':demo-race:'||i)::uuid,club,series,'Demo · '||title,d::date,'13:00',
    case when i<=3 then 'completed'::public.event_status else 'scheduled' end,
    case when i<=3 then 'finalized'::public.race_session_status else 'setup' end,
    (select id from public.courses where club_id=club and course_number='29'),
    'Monterey Bay','Fictional December 2026 race',
    case when i<=3 then (d||' 13:00-08')::timestamptz end,
    case when i<=3 then (d||' 14:30-08')::timestamptz end,true
  from (values (1,'2026-12-02','Midweek Opener'),(2,'2026-12-05','Winter Buoy Race'),
    (3,'2026-12-09','Wednesday Pursuit'),(4,'2026-12-13','Winter Sunday Race'),
    (5,'2026-12-16','Wednesday Buoy Race'),(6,'2026-12-20','Holiday Regatta'),
    (7,'2026-12-27','December Finale')) e(i,d,title)
  on conflict(id) do nothing;

  insert into public.event_crew_slots(club_id,id,event_id,role,member_id,member_name,status,sort_order)
  select club, md5(e.id||':demo-duty:'||i)::uuid,e.id,r::public.crew_role,
    m.id,m.first_name||' '||m.last_name,
    case when e.status='completed' then 'confirmed'::public.confirmation_status else 'pending' end,i
  from public.race_events e
  cross join unnest(array['pro','signal_boat','mark_boat','safety_boat']) with ordinality as roles(r,i)
  join public.members m on m.id=md5(club||':demo-member:'||i)::uuid
  where e.series_id=series on conflict(id) do nothing;

  insert into public.race_starts(id,club_id,event_id,fleet_id,class_name,warning_signal_at,
      prep_signal_at,start_at,is_demo)
  select md5(e.id||':demo-start:'||f.code)::uuid,club,e.id,f.id,f.name,
    t.start_at-interval '5 minutes',t.start_at-interval '4 minutes',t.start_at,true
  from public.race_events e
  join public.fleets f on f.club_id=club and f.code in ('santana22','shields')
  cross join lateral (select e.started_at +
    case when f.code='shields' then interval '5 minutes' else interval '0 minutes' end as start_at) t
  where e.series_id=series and e.status='completed' on conflict(id) do nothing;

  insert into public.boat_checkins(id,club_id,event_id,boat_id,sail_number,boat_name,
      boat_class,checked_in_at,crew_count,is_demo)
  select md5(e.id||':demo-checkin:'||b.id)::uuid,club,e.id,b.id,b.sail_number,b.boat_name,
    b.boat_class,e.started_at-interval '30 minutes',3,true
  from public.race_events e join public.boats b on b.club_id=club and b.sail_number like 'DEMO-%'
  where e.series_id=series and e.status='completed' on conflict(id) do nothing;

  insert into public.finish_records(id,club_id,event_id,race_start_id,boat_checkin_id,boat_id,
      sail_number,boat_name,finished_at,elapsed_seconds,corrected_seconds,position,is_demo)
  select md5(c.id||':demo-finish')::uuid,club,e.id,s.id,c.id,b.id,c.sail_number,c.boat_name,
    s.start_at + make_interval(secs => t.elapsed),t.elapsed,t.elapsed,t.place,true
  from public.race_events e join public.boat_checkins c on c.event_id=e.id
  join public.boats b on b.id=c.boat_id
  join public.race_starts s on s.event_id=e.id and s.fleet_id=b.fleet_id
  cross join lateral (select 1+(right(b.sail_number,1)::int+extract(day from e.event_date)::int)%2 as place) p
  cross join lateral (select 2100+p.place*40 as elapsed,p.place) t
  where e.series_id=series and c.is_demo on conflict(id) do update set
    finished_at=excluded.finished_at,elapsed_seconds=excluded.elapsed_seconds,
    corrected_seconds=excluded.corrected_seconds;

  -- GPS positions on MY1 -> C -> X, sampled from each fleet's start.
  -- Small lateral offsets distinguish boats without moving start or finish.
  with boats_on_course as (
    select f.event_id,b.id,b.sail_number,s.start_at,f.elapsed_seconds::int as seconds,
      (right(b.sail_number,1)::int-2.5)*0.00025 as offset_deg
    from public.finish_records f
    join public.race_events e on e.id=f.event_id and e.series_id=series
    join public.race_starts s on s.id=f.race_start_id
    join public.boats b on b.id=f.boat_id
    where f.is_demo
  ), samples as (
    select b.*,t.seconds_from_start,
      t.seconds_from_start::double precision/b.seconds as progress
    from boats_on_course b
    cross join lateral generate_series(0,b.seconds,20) t(seconds_from_start)
  ), positions as (
    select p.*,p.start_at+make_interval(secs=>p.seconds_from_start) as recorded_at,
      case when progress<0.58 then a.latitude+(c.latitude-a.latitude)*progress/0.58
        else c.latitude+(x.latitude-c.latitude)*(progress-0.58)/0.42 end
        + p.offset_deg*sin(progress*pi()) as lat,
      case when progress<0.58 then a.longitude+(c.longitude-a.longitude)*progress/0.58
        else c.longitude+(x.longitude-c.longitude)*(progress-0.58)/0.42 end as lon
    from samples p
    join public.marks a on a.club_id=club and a.code='1'
    join public.marks c on c.club_id=club and c.code='C'
    join public.marks x on x.club_id=club and x.code='X'
  )
  insert into public.track_points(club_id,event_id,boat_key,recorded_at,lat,lon,speed_kts,accuracy_m)
  select club,p.event_id,p.id::text,p.recorded_at,p.lat,p.lon,4.1+0.3*sin(progress*6*pi()),5
  from positions p
  where not exists(select from public.track_points t where t.event_id=p.event_id
    and t.boat_key=p.id::text and t.recorded_at=p.recorded_at);

  insert into public.race_tracks(club_id,event_id,boat_key,course_id,boat_name,sail_number,
      boat_class,started_at,finished_at,point_count)
  select club,e.id,b.id::text,e.course_id,b.boat_name,b.sail_number,b.boat_class,
    min(t.recorded_at),max(t.recorded_at),count(*)::int
  from public.race_events e join public.track_points t on t.event_id=e.id
  join public.boats b on b.id::text=t.boat_key and b.club_id=club
  where e.series_id=series
  group by e.id,b.id
  on conflict(event_id,boat_key) do update set
    started_at=excluded.started_at,finished_at=excluded.finished_at,point_count=excluded.point_count;

  insert into public.checklists(id,club_id,name,type,items)
  select md5(club||':demo-checklist:'||i)::uuid,club,'Demo · '||name, kind::public.checklist_type,
    jsonb_build_array(jsonb_build_object('id','1','title',task,'isCritical',true,'order',0))
  from (values (1,'Signal boat departure','pre_race','Test VHF and horn'),
    (2,'Safety boat','safety','Check PFDs and tow line'),
    (3,'Results closeout','post_race','Confirm all boats accounted for'),
    (4,'Mark boat inventory','custom','Count anchors and spare lines')) v(i,name,kind,task)
  on conflict(id) do nothing;

  insert into public.checklist_completions(id,club_id,event_id,checklist_id,checklist_name,
      started_at,completed_at,signed_off_at,status,items)
  select md5(e.id||':demo-completion')::uuid,club,e.id,c.id,c.name,
    e.started_at-interval '45 minutes',e.started_at-interval '35 minutes',
    e.started_at-interval '30 minutes','signed_off',
    '[{"itemId":"1","checked":true,"note":"VHF and horn tested"}]'
  from public.race_events e
  join public.checklists c on c.id=md5(club||':demo-checklist:1')::uuid
  where e.series_id=series and e.status='completed' on conflict(id) do nothing;

  insert into public.fleet_broadcasts(id,club_id,event_id,sent_by_name,message,is_demo,sent_at)
  select md5(e.id||':demo-broadcast:'||i)::uuid,club,e.id,'Demo Race Committee',message,true,
    e.started_at+make_interval(mins=>delta)
  from public.race_events e
  cross join (values (1,-30,'Check-in is open on VHF 68'),
    (2,-5,'Course 29 posted for both fleets'),
    (3,5,'Both fleets have started'),
    (4,80,'Provisional results are available')) b(i,delta,message)
  where e.series_id=series and e.status='completed' on conflict(id) do nothing;

  insert into public.maintenance_requests(id,club_id,title,description,category,status)
  select md5(club||':demo-maintenance:'||i)::uuid,club,'Demo · '||title,description,category::public.maintenance_category,status::public.maintenance_status
  from (values (1,'Recharge VHF batteries','Charge both handheld radios','electronics','reported'),
    (2,'Replace halyard shackle','Spare is in the rigging locker','rigging','in_progress'),
    (3,'Inspect bilge pump','Pump tested at dock','electrical','completed'),
    (4,'Restock safety kit','Replace expired items','safety','awaiting_parts')) v(i,title,description,category,status)
  on conflict(id) do nothing;

  insert into public.incidents(id,club_id,event_id,event_name,description,location_detail,reported_at,status)
  select md5(e.id||':demo-incident')::uuid,club,e.id,e.name,
    case extract(day from e.event_date) when 2 then 'Late check-in following VHF interference'
      when 5 then 'Two boats reported close rounding at Mark C' else 'Loose fender recovered by safety boat' end,
    'Monterey Bay',e.started_at+interval '45 minutes','resolved'
  from public.race_events e where e.series_id=series and e.status='completed' on conflict(id) do nothing;

  insert into public.weather_entries(id,club_id,event_id,observed_at,source,tag,wind_speed_kts,
      wind_gust_kts,wind_direction_deg,wind_direction_label,temperature_f,notes)
  select md5(e.id||':demo-weather:'||i)::uuid,club,e.id,e.started_at+make_interval(mins=>(i*15-30)::int),
    'manual',tag,8+i,12+i,270,'W',55+i,'Fictional observation'
  from public.race_events e
  cross join unnest(array['pre_race','race_start','race_finish','post_race']) with ordinality as weather(tag,i)
  where e.series_id=series and e.status='completed' on conflict(id) do nothing;
end $demo$;

commit;
