-- Idempotent MPYC club settings seed (branding, race map defaults, all 12 weather stations).
-- Non-destructive: merges defaults under any values already saved in club_settings.
-- Do NOT run this file for other yacht clubs.
begin;

insert into public.clubs (slug, name, short_name, timezone, home_lat, home_lon)
values ('mpyc', 'Monterey Peninsula Yacht Club', 'MPYC', 'America/Los_Angeles', 36.6053, -121.8885)
on conflict (slug) do update set
  name = excluded.name,
  short_name = excluded.short_name,
  timezone = excluded.timezone,
  home_lat = excluded.home_lat,
  home_lon = excluded.home_lon;

insert into public.club_settings (club_id, key, value)
values (
  (select id from public.clubs where slug = 'mpyc'),
  'branding',
  '{
    "clubName": "Monterey Peninsula Yacht Club",
    "shortName": "MPYC"
  }'::jsonb
)
on conflict (club_id, key) do update set
  value = excluded.value || public.club_settings.value;

insert into public.club_settings (club_id, key, value)
values (
  (select id from public.clubs where slug = 'mpyc'),
  'race',
  '{
    "handicapSystem": "PHRF",
    "timingPrecision": "seconds",
    "startSequenceMinutes": 5,
    "mapCenterLat": 36.625,
    "mapCenterLon": -121.89,
    "mapDefaultZoom": 13.0
  }'::jsonb
)
on conflict (club_id, key) do update set
  value = excluded.value || public.club_settings.value;

insert into public.club_settings (club_id, key, value)
values (
  (select id from public.clubs where slug = 'mpyc'),
  'weather',
  '{
    "windAlertThreshold": 25,
    "pollingMinutes": 15,
    "units": "imperial",
    "stations": [
      {"id": "MPYC_AMBIENT", "name": "MPYC Weather Station", "type": "ambient", "lat": 36.602151, "lon": -121.889857, "distanceMi": 0.0, "isPrimary": true, "dashboardId": "c9abd46f417ec863a55314fa860ddec2"},
      {"id": "KMRY", "name": "Monterey Regional Airport", "type": "nws", "lat": 36.59047, "lon": -121.84875, "distanceMi": 2.7, "isPrimary": false},
      {"id": "KOAR", "name": "Marina Municipal / Fort Ord", "type": "nws", "lat": 36.68, "lon": -121.77, "distanceMi": 8.8, "isPrimary": false},
      {"id": "9413450", "name": "Monterey Harbor (NOAA Tide)", "type": "coops", "lat": 36.60889, "lon": -121.89139, "distanceMi": 0.0, "isPrimary": false},
      {"id": "KCAMONTE115", "name": "MPYC", "type": "wunderground", "lat": 36.601, "lon": -121.891, "distanceMi": 0.6, "isPrimary": false},
      {"id": "KCAMONTE140", "name": "Vorticity / Old Town", "type": "wunderground", "lat": 36.600, "lon": -121.894, "distanceMi": 0.7, "isPrimary": false},
      {"id": "KCAPACIF27", "name": "Lovers Point", "type": "wunderground", "lat": 36.626, "lon": -121.916, "distanceMi": 1.8, "isPrimary": false},
      {"id": "KCASEASI10", "name": "Sand City", "type": "wunderground", "lat": 36.621, "lon": -121.849, "distanceMi": 2.4, "isPrimary": false},
      {"id": "KCAMONTE4", "name": "Monte Vista", "type": "wunderground", "lat": 36.588, "lon": -121.870, "distanceMi": 2.2, "isPrimary": false},
      {"id": "KCAPACIF126", "name": "Asilomar / Pacific Grove", "type": "wunderground", "lat": 36.622, "lon": -121.937, "distanceMi": 2.8, "isPrimary": false},
      {"id": "KCASEASI29", "name": "Seaside High School", "type": "wunderground", "lat": 36.624, "lon": -121.847, "distanceMi": 3.0, "isPrimary": false},
      {"id": "KCACARME151", "name": "Hudson Meadow / Pt. Lobos", "type": "wunderground", "lat": 36.522, "lon": -121.945, "distanceMi": 6.5, "isPrimary": false}
    ]
  }'::jsonb
)
on conflict (club_id, key) do update set
  value = excluded.value || public.club_settings.value;

commit;
