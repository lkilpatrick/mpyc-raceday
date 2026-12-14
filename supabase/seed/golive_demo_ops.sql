-- Sample protests, a redress request, a complaint and maintenance requests
-- for the go-live walkthrough. Every row is is_demo = true and its text
-- starts with "[DEMO]"; supabase/seed/clear_demo_ops.sql removes them.
-- Safe to run more than once (fixed ids, on conflict do nothing).
-- Applies to the club with slug 'mpyc'; uses the demo event and DEMO-* boats
-- when they exist.
begin;
do $seed$
declare
  club uuid := (select id from public.clubs where slug = 'mpyc');
  ev uuid;
  ev_name text := 'Demo Race Day';
  i1 uuid := 'de300000-0000-4000-8000-000000000001';
  i2 uuid := 'de300000-0000-4000-8000-000000000002';
  i3 uuid := 'de300000-0000-4000-8000-000000000003';
  i4 uuid := 'de300000-0000-4000-8000-000000000004';
begin
  if club is null then raise exception 'club mpyc not found'; end if;
  select id, name into ev, ev_name from public.race_events
   where club_id = club and is_demo order by event_date desc limit 1;
  ev_name := coalesce(ev_name, 'Demo Race Day');

  insert into public.incidents(id, club_id, event_id, event_name, race_number, reported_by_name,
                               incident_time, description, location_on_course, location_detail,
                               course_name, rules_alleged, status, hearing, witnesses, is_demo)
  values
    (i1, club, ev, ev_name, 1, 'Velocity (DEMO-1234)', now() - interval '3 hours',
     '[DEMO] Port/starboard on the first beat. Fast Forward on port tacked late and Velocity '
     'had to bear away hard to avoid contact. Hail "Protest" and red flag displayed.',
     'beat', 'About 200 m below mark 1, starboard layline', 'Course 1', '{10}',
     'hearing_scheduled',
     jsonb_build_object('scheduledAt', (current_date + 2)::text || 'T18:00:00-08:00',
                        'location', 'Clubhouse bar', 'juryMembers', jsonb_build_array('PRO', 'Jury chair')),
     '{Sea Breeze}', true),
    (i2, club, ev, ev_name, 1, 'Wind Dancer (DEMO-333)', now() - interval '2 hours 40 minutes',
     '[DEMO] Mark-room at mark X. Easy Rider was inside at the zone but Wind Dancer did not give room; '
     'contact between hulls, no damage. Easy Rider took a one-turn penalty.',
     'mark', 'Mark X rounding, zone entry', 'Course 1', '{18.2}',
     'reported', null, '{}', true),
    (i3, club, ev, ev_name, 1, 'Salty Dog (DEMO-101)', now() - interval '2 hours',
     '[DEMO] Request for redress: Salty Dog stood by a capsized dinghy for 10 minutes at the RC '
     'request and finished last.',
     'reach', 'Between marks 1 and X', 'Course 1', '{60.1(b),62.1(c)}',
     'hearing_complete',
     jsonb_build_object('findingOfFact', 'Salty Dog gave help as required by rule 1.1 at RC request.',
                        'decisionNotes', 'Redress given: average points for race 1.', 'penalty', 'none'),
     '{RC signal boat}', true),
    (i4, club, ev, ev_name, null, 'Club member (shore)', now() - interval '1 hour',
     '[DEMO] Complaint: a spectator power boat crossed the start line area at speed during the '
     '5-minute sequence. Asking RC to brief spectators and patrol before the next start.',
     'start', 'Start line, pin end', 'Course 1', '{}',
     'resolved', null, '{}', true)
  on conflict (id) do nothing;

  update public.incidents set resolution = '[DEMO] Safety boat will patrol the line from the warning signal.'
   where id = i4 and resolution = '';

  insert into public.incident_boats(id, club_id, incident_id, boat_id, sail_number, boat_name, boat_class, role)
  select v.id::uuid, club, v.inc, b.id, v.sail, coalesce(b.boat_name, v.name), coalesce(b.boat_class, ''), v.role::public.incident_boat_role
    from (values
      ('de310000-0000-4000-8000-000000000001', i1, 'DEMO-1234', 'Velocity', 'protesting'),
      ('de310000-0000-4000-8000-000000000002', i1, 'DEMO-747',  'Fast Forward', 'protested'),
      ('de310000-0000-4000-8000-000000000003', i1, 'DEMO-107',  'Sea Breeze', 'witness'),
      ('de310000-0000-4000-8000-000000000004', i2, 'DEMO-333',  'Wind Dancer', 'protested'),
      ('de310000-0000-4000-8000-000000000005', i2, 'DEMO-55',   'Easy Rider', 'protesting'),
      ('de310000-0000-4000-8000-000000000006', i3, 'DEMO-101',  'Salty Dog', 'protesting')
    ) as v(id, inc, sail, name, role)
    left join public.boats b on b.club_id = club and b.sail_number = v.sail
  on conflict (id) do nothing;

  insert into public.incident_comments(id, club_id, incident_id, author_name, text)
  values
    ('de320000-0000-4000-8000-000000000001', club, i1, 'Race Committee',
     '[DEMO] Protest received within the time limit. Hearing scheduled; parties notified.'),
    ('de320000-0000-4000-8000-000000000002', club, i4, 'Race Committee',
     '[DEMO] Spoke with the boat owner; added a spectator note to the next sailing instructions.')
  on conflict (id) do nothing;

  insert into public.maintenance_requests(id, club_id, boat_name, title, description, priority,
                                          category, status, reported_by_name, is_demo)
  values
    ('de330000-0000-4000-8000-000000000001', club, 'Mark Boat', '[DEMO] Outboard hard to start',
     'Needed 6 pulls cold; idles rough. Check plugs and fuel filter before Saturday.', 'high',
     'engine', 'acknowledged', 'Mark boat driver', true),
    ('de330000-0000-4000-8000-000000000002', club, 'Race Equipment', '[DEMO] Mark X inflatable losing air',
     'Soft after 2 hours on the water; valve may be leaking.', 'medium',
     'general', 'reported', 'RC chair', true),
    ('de330000-0000-4000-8000-000000000003', club, 'Signal Boat', '[DEMO] VHF handheld will not hold charge',
     'Spare handheld dies within an hour. Replace battery pack.', 'low',
     'electronics', 'awaiting_parts', 'PRO', true)
  on conflict (id) do nothing;

  raise notice 'Demo ops seeded: % incidents, % maintenance requests (event %)',
    (select count(*) from public.incidents where club_id = club and is_demo),
    (select count(*) from public.maintenance_requests where club_id = club and is_demo),
    coalesce(ev::text, 'none');
end $seed$;
commit;
