-- Tables the app watches with Supabase Realtime (postgres_changes, used by
-- the Dart client's .stream()). RLS still applies to every change event.
-- Additive only: adds each table to the supabase_realtime publication if
-- it isn't there yet. Live GPS uses Broadcast channels, not this.

do $$
declare
  t text;
begin
  foreach t in array array['audit_logs','boat_checkins','boat_crew_assignments','boats','broadcast_acks','chat_messages','checklist_completions','checklists','club_memberships','club_settings','courses','event_crew_slots','finish_records','fleet_broadcasts','fleet_notifications','fleets','handicap_ratings','incident_comments','incidents','live_positions','maintenance_comments','maintenance_requests','marks','members','race_events','race_starts','scheduled_maintenance','season_series','user_profiles','weather_alerts','weather_current','weather_entries','wind_groups']
  loop
    if not exists (
      select 1 from pg_publication_tables
      where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = t
    ) then
      execute format('alter publication supabase_realtime add table public.%I', t);
    end if;
  end loop;
end
$$;
