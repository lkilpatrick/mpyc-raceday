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

  insert into public.members(id,club_id,first_name,last_name,membership_status,notifications_enabled,
      signal_number,member_number,email,membership_category)
  select md5(club||':demo-member:'||i)::uuid,club,'Demo',name,'active',false,
    'D10'||i,'DEMO-'||i,'demo.'||lower(name)||'@example.test','Regular'
  from unnest(array['Taylor','Morgan','Reed','Cameron','Park','Brooks','Rivera','Chen']) with ordinality as m(name,i)
  on conflict(id) do nothing;

  insert into public.boats(id,club_id,sail_number,boat_name,boat_class,fleet_id,owner_member_id)
  select md5(club||':demo-boat:'||i)::uuid,club,'DEMO-'||i,b.name,f.name,f.id,
    md5(club||':demo-member:'||i)::uuid
  from unnest(array['Sea Glass','Tide Line','Blue Heron','Windward']) with ordinality as b(name,i)
  join public.fleets f on f.club_id=club and f.code=case when i<=2 then 'santana22' else 'shields' end
  on conflict(id) do nothing;

  -- The first four people skipper the boats. The other four run the race.
  update public.boats b set owner_name=m.first_name||' '||m.last_name,
    email='demo.'||lower(m.last_name)||'@example.test', phrf_rating=case when i<=2 then 168 else 126 end
  from generate_series(1,4) i, public.members m
  where b.id=md5(club||':demo-boat:'||i)::uuid and m.id=b.owner_member_id;
  update public.members m set boat_name=b.boat_name, sail_number=b.sail_number,
    boat_class=b.boat_class, phrf_rating=b.phrf_rating
  from public.boats b, generate_series(1,4) i
  where b.id=md5(club||':demo-boat:'||i)::uuid and m.id=b.owner_member_id;

  -- Fictional activity for the local sync history. No Clubspot calls.
  insert into public.server_logs(club_id,kind,summary,details,created_at)
  select club,'member_sync','December demo roster',jsonb_build_object(
    'newCount',added,'updatedCount',changed,'unchangedCount',unchanged,
    'heldCount',0,'errors','[]'::jsonb),stamp::timestamptz
  from (values ('2026-12-01 08:00-08',8,0,0),('2026-12-08 08:00-08',0,2,6)) v(stamp,added,changed,unchanged)
  where not exists (select from public.server_logs l where l.club_id=club
    and l.summary='December demo roster' and l.created_at=stamp::timestamptz);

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
    case when e.status='completed' or i<=3 then 'confirmed'::public.confirmation_status
      when e.event_date='2026-12-20' then 'declined' else 'pending' end,i
  from public.race_events e
  cross join unnest(array['pro','signal_boat','mark_boat','safety_boat']) with ordinality as roles(r,i)
  join public.members m on m.id=md5(club||':demo-member:'||(i+4))::uuid
  where e.series_id=series on conflict(id) do update set member_id=excluded.member_id,
    member_name=excluded.member_name,status=excluded.status;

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
      boat_class,checked_in_at,crew_count,is_demo,skipper_member_id,skipper_name,
      phrf_rating,souls_on_board,safety_equipment_verified)
  select md5(e.id||':demo-checkin:'||b.id)::uuid,club,e.id,b.id,b.sail_number,b.boat_name,
    b.boat_class,coalesce(e.started_at,'2026-12-13 13:00-08')-make_interval(mins=>45-i*3),
    3,true,b.owner_member_id,b.owner_name,b.phrf_rating,4,true
  from public.race_events e cross join generate_series(1,4) i
  join public.boats b on b.id=md5(club||':demo-boat:'||i)::uuid
  where e.series_id=series and (e.status='completed' or e.event_date='2026-12-13')
  on conflict(id) do update set skipper_member_id=excluded.skipper_member_id,
    skipper_name=excluded.skipper_name,phrf_rating=excluded.phrf_rating,
    souls_on_board=excluded.souls_on_board,safety_equipment_verified=true;

  update public.boats b set race_count=stats.races,last_raced_at=stats.last_race
  from (select c.boat_id,count(*) as races,max(e.started_at) as last_race
    from public.boat_checkins c join public.race_events e on e.id=c.event_id
    where e.series_id=series and e.status='completed' and c.is_demo group by c.boat_id) stats
  where b.id=stats.boat_id;

  insert into public.finish_records(id,club_id,event_id,race_start_id,boat_checkin_id,boat_id,
      sail_number,boat_name,finished_at,elapsed_seconds,corrected_seconds,position,is_demo)
  select md5(c.id||':demo-finish')::uuid,club,e.id,s.id,c.id,b.id,c.sail_number,c.boat_name,
    s.start_at + make_interval(secs => t.elapsed),t.elapsed,t.elapsed,t.place,true
  from public.race_events e join public.boat_checkins c on c.event_id=e.id
  join public.boats b on b.id=c.boat_id
  join public.race_starts s on s.event_id=e.id and s.fleet_id=b.fleet_id
  cross join lateral (select 1+(right(b.sail_number,1)::int+extract(day from e.event_date)::int)%2 as place) p
  cross join lateral (select 2100+p.place*40 as elapsed,p.place) t
  where e.series_id=series and e.status='completed' and c.is_demo on conflict(id) do update set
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

  insert into public.fleet_broadcasts(id,club_id,event_id,sent_by_name,message,is_demo,sent_at,delivery_count)
  select md5(e.id||':demo-broadcast:'||i)::uuid,club,e.id,'Demo Race Committee',message,true,
    e.started_at+make_interval(mins=>delta),4
  from public.race_events e
  cross join (values (1,-30,'Check-in is open on VHF 68'),
    (2,-5,'Course 29 posted for both fleets'),
    (3,5,'Both fleets have started'),
    (4,80,'Provisional results are available')) b(i,delta,message)
  where e.series_id=series and e.status='completed' on conflict(id) do update set delivery_count=4;

  insert into public.maintenance_requests(id,club_id,title,description,category,status)
  select md5(club||':demo-maintenance:'||i)::uuid,club,'Demo · '||title,description,category::public.maintenance_category,status::public.maintenance_status
  from (values (1,'Recharge VHF batteries','Charge both handheld radios','electronics','reported'),
    (2,'Replace halyard shackle','Spare is in the rigging locker','rigging','in_progress'),
    (3,'Inspect bilge pump','Pump tested at dock','electrical','completed'),
    (4,'Restock safety kit','Replace expired items','safety','awaiting_parts')) v(i,title,description,category,status)
  on conflict(id) do nothing;

  -- Boat names match the four maintenance dashboard cards.
  update public.maintenance_requests r set boat_name=v.boat,priority=v.priority::public.maintenance_priority,
    estimated_cost=v.cost,reported_by_name='Demo Park',reported_at='2026-12-09 15:00-08',
    completed_at=case when i=3 then '2026-12-10 11:00-08'::timestamptz end,
    completion_notes=case when i=3 then 'Float switch and discharge tested at dock.' end
  from (values (1,'Signal Boat','high',45),(2,'Mark Boat','medium',85),
    (3,'Duncan''s Watch','low',120),(4,'Safety Boat','high',65)) v(i,boat,priority,cost)
  where r.id=md5(club||':demo-maintenance:'||i)::uuid;

  insert into public.scheduled_maintenance(id,club_id,boat_name,title,description,
      interval_days,last_completed_at,next_due_at)
  select md5(club||':demo-schedule:'||i)::uuid,club,boat,title,task,days,
    due::timestamptz-make_interval(days=>days),due::timestamptz
  from (values
    (1,'Signal Boat','Radio check','Test handheld radios and chargers',7,'2026-12-12 09:00-08'),
    (2,'Mark Boat','Ground tackle','Inspect anchor lines and shackles',30,'2026-12-16 09:00-08'),
    (3,'Safety Boat','Safety inventory','Count PFDs and check expiry dates',30,'2026-12-20 09:00-08'),
    (4,'Duncan''s Watch','Engine service','Change oil and record engine hours',90,'2026-12-27 09:00-08')
  ) v(i,boat,title,task,days,due) on conflict(id) do nothing;

  update public.checklist_completions c set boat_name='Signal Boat'
  from public.race_events e where e.series_id=series and c.id=md5(e.id||':demo-completion')::uuid;
  insert into public.checklist_completions(id,club_id,event_id,checklist_id,checklist_name,
      boat_name,started_at,completed_at,signed_off_at,status,items)
  select md5(e.id||':demo-closeout')::uuid,club,e.id,c.id,c.name,'Safety Boat',
    e.started_at+interval '1 hour',e.started_at+interval '70 minutes',
    e.started_at+interval '75 minutes','signed_off','[{"itemId":"1","checked":true}]'
  from public.race_events e join public.checklists c on c.id=md5(club||':demo-checklist:3')::uuid
  where e.series_id=series and e.status='completed' on conflict(id) do nothing;

  insert into public.checklist_completions(id,club_id,event_id,checklist_id,checklist_name,
      boat_name,started_at,status,items)
  select md5(e.id||':demo-safety')::uuid,club,e.id,c.id,c.name,'Safety Boat',
    '2026-12-13 10:00-08','in_progress','[{"itemId":"1","checked":false}]'
  from public.race_events e join public.checklists c on c.id=md5(club||':demo-checklist:2')::uuid
  where e.series_id=series and e.event_date='2026-12-13' on conflict(id) do nothing;

  insert into public.incidents(id,club_id,event_id,event_name,description,location_detail,reported_at,status)
  select md5(e.id||':demo-incident')::uuid,club,e.id,e.name,
    case extract(day from e.event_date) when 2 then 'Late check-in following VHF interference'
      when 5 then 'Two boats reported close rounding at Mark C' else 'Loose fender recovered by safety boat' end,
    'Monterey Bay',e.started_at+interval '45 minutes','resolved'
  from public.race_events e where e.series_id=series and e.status='completed' on conflict(id) do nothing;

  update public.incidents a set course_name='Course 29', reported_by_name='Demo Chen',
    rules_alleged=case when e.event_date='2026-12-05'
      then array['18 – Mark-Room'] else '{}'::text[] end,
    incident_time=a.reported_at-interval '10 minutes',resolution=case extract(day from e.event_date)
      when 2 then 'Check-in confirmed by radio before the warning signal.'
      when 5 then 'The skippers agreed that mark-room was given. Protest withdrawn.'
      else 'Safety boat retrieved the fender and returned it ashore.' end
  from public.race_events e where e.series_id=series and a.id=md5(e.id||':demo-incident')::uuid;

  insert into public.incident_boats(id,club_id,incident_id,boat_id,sail_number,boat_name,
      skipper_name,boat_class,role)
  select md5(a.id||':demo-boat:'||i)::uuid,club,a.id,b.id,b.sail_number,b.boat_name,
    b.owner_name,b.boat_class,role::public.incident_boat_role
  from public.race_events e join public.incidents a on a.id=md5(e.id||':demo-incident')::uuid
  cross join (values (1,'protesting'),(2,'protested')) v(i,role)
  join public.boats b on b.id=md5(club||':demo-boat:'||i)::uuid
  where e.series_id=series and e.event_date='2026-12-05' on conflict(id) do nothing;

  insert into public.weather_entries(id,club_id,event_id,observed_at,source,tag,wind_speed_kts,
      wind_gust_kts,wind_direction_deg,wind_direction_label,temperature_f,notes)
  select md5(e.id||':demo-weather:'||i)::uuid,club,e.id,e.started_at+make_interval(mins=>(array[-30,0,45,75])[i]),
    'manual',tag,base+i,base+i+4,deg,dir,55+i,'Fictional observation'
  from public.race_events e
  join (values (2,6,225,'SW'),(5,10,292,'WNW'),(9,8,270,'W')) w(day_no,base,deg,dir)
    on w.day_no=extract(day from e.event_date)
  cross join unnest(array['pre_race','race_start','race_finish','post_race']) with ordinality as weather(tag,i)
  where e.series_id=series and e.status='completed' on conflict(id) do update set
    observed_at=excluded.observed_at,wind_speed_kts=excluded.wind_speed_kts,
    wind_gust_kts=excluded.wind_gust_kts,wind_direction_deg=excluded.wind_direction_deg,
    wind_direction_label=excluded.wind_direction_label;
end $demo$;

commit;
