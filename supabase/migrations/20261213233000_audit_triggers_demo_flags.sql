-- ════════════════════════════════════════════════════════════════════
-- Server-side audit trail, demo flags for incidents and maintenance.
--
-- Until now only a handful of web screens wrote audit_logs from the
-- client (best effort, silently dropped on error), so race control,
-- protests, maintenance, courses, fleet and most member changes left no
-- trace. A row trigger on each table that matters now records every
-- insert, update and delete, whoever makes it (app, RPC, Edge Function or
-- SQL). Entries carry source = 'db'. High-volume telemetry (GPS tracks,
-- live positions, push queue, chat) is deliberately not audited.
--
-- Personal and secret values are never copied into the log: for the
-- columns in private.audit_redacted_columns() only the fact that they
-- changed is kept.
-- ════════════════════════════════════════════════════════════════════

-- ── Demo flags so sample records are easy to find and clear ──────────
alter table public.incidents add column if not exists is_demo boolean not null default false;
alter table public.maintenance_requests add column if not exists is_demo boolean not null default false;
alter table public.scheduled_maintenance add column if not exists is_demo boolean not null default false;

-- ── Audit helpers ────────────────────────────────────────────────────
create or replace function private.audit_redacted_columns()
returns text[] language sql immutable set search_path = '' as $$
  select array[
    'email', 'mobile_number', 'phone', 'date_of_birth',  -- member PII
    'secret_id', 'config',                               -- integration secrets/config
    'raw', 'photos', 'attachments', 'photo_path',        -- bulky or storage paths
    'updated_at', 'created_at'                           -- noise
  ]::text[];
$$;

-- A short human label for the row, used in the audit list.
create or replace function private.audit_label(r jsonb)
returns text language sql immutable set search_path = '' as $$
  select left(coalesce(
    nullif(r->>'title', ''),
    nullif(r->>'name', ''),
    nullif(r->>'boat_name', ''),
    nullif(trim(coalesce(r->>'first_name', '') || ' ' || coalesce(r->>'last_name', '')), ''),
    nullif(r->>'sail_number', ''),
    nullif(r->>'event_name', ''),
    nullif(r->>'key', ''),
    nullif(r->>'provider', ''),
    nullif(r->>'description', ''),
    nullif(r->>'text', ''),
    ''
  ), 120);
$$;

create or replace function private.audit_row_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  category   text := tg_argv[0];
  entity     text := coalesce(tg_argv[1], tg_table_name);
  new_j      jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end;
  old_j      jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end;
  row_j      jsonb := coalesce(new_j, old_j);
  redacted   text[] := private.audit_redacted_columns();
  changes    jsonb := '{}'::jsonb;
  k          text;
  verb       text;
  club       uuid;
  uid        uuid := auth.uid();
  uname      text;
  entity_key text;
begin
  -- Automated station readings and other server-only rows would flood the log.
  if tg_table_name = 'weather_entries' and coalesce(row_j->>'source', 'manual') <> 'manual' then
    return null;
  end if;

  club := nullif(row_j->>'club_id', '')::uuid;
  if club is null then return null; end if;
  -- A club being deleted cascades to its rows; there is nothing to log to.
  if not exists (select 1 from public.clubs c where c.id = club) then return null; end if;

  if tg_op = 'UPDATE' then
    for k in select jsonb_object_keys(new_j) loop
      if new_j->k is distinct from old_j->k and not (k = any(array['updated_at'])) then
        if k = any(redacted) then
          changes := changes || jsonb_build_object(k, jsonb_build_object('changed', true));
        else
          changes := changes || jsonb_build_object(k, jsonb_build_object('from', old_j->k, 'to', new_j->k));
        end if;
      end if;
    end loop;
    if changes = '{}'::jsonb then return null; end if;   -- touch-only update
  end if;

  verb := case tg_op
    when 'INSERT' then 'created'
    when 'DELETE' then 'deleted'
    else case
      when changes ? 'roles' then 'roles_changed'
      when changes ? 'status' or changes ? 'session_status' then 'status_changed'
      else 'updated'
    end
  end;

  entity_key := coalesce(
    row_j->>'id',
    case when row_j ? 'user_id' then row_j->>'user_id' end,
    case when row_j ? 'key' then row_j->>'key' end,
    case when row_j ? 'provider' then row_j->>'provider' end,
    case when row_j ? 'station_id' then row_j->>'station_id' end,
    ''
  );

  if uid is not null then
    select nullif(trim(m.first_name || ' ' || m.last_name), '') into uname
      from public.members m where m.user_id = uid and m.club_id = club limit 1;
    uname := coalesce(uname, auth.jwt()->>'email', uid::text);
  else
    uname := 'system';
  end if;

  insert into public.audit_logs(club_id, user_id, user_name, action, category,
                                entity_type, entity_id, details, source)
  values (
    club, uid, uname, entity || '.' || verb, category, entity, entity_key,
    jsonb_strip_nulls(jsonb_build_object(
      'label', nullif(private.audit_label(row_j), ''),
      'changes', case when tg_op = 'UPDATE' then changes end,
      'is_demo', case when (row_j->>'is_demo')::boolean then true end,
      'event_id', row_j->>'event_id'
    )),
    'db'
  );
  return null;
end;
$$;

revoke all on function private.audit_row_change() from public, anon, authenticated;

-- ── Attach to every table whose changes matter ───────────────────────
do $$
declare
  spec text[];
begin
  foreach spec slice 1 in array array[
    -- table                    category        entity
    ['club_memberships',        'member',       'membership'],
    ['members',                 'member',       'member'],
    ['user_profiles',           'member',       'profile'],
    ['club_settings',           'settings',     'setting'],
    ['club_integrations',       'settings',     'integration'],
    ['fleets',                  'fleet',        'fleet'],
    ['boats',                   'fleet',        'boat'],
    ['handicap_ratings',        'fleet',        'handicap'],
    ['marks',                   'course',       'mark'],
    ['courses',                 'course',       'course'],
    ['season_series',           'race',         'series'],
    ['race_events',             'race',         'race_event'],
    ['race_starts',             'race',         'race_start'],
    ['boat_checkins',           'checkin',      'boat_checkin'],
    ['water_checkins',          'checkin',      'water_checkin'],
    ['finish_records',          'timing',       'finish'],
    ['fleet_broadcasts',        'race',         'broadcast'],
    ['event_crew_slots',        'crew',         'crew_slot'],
    ['boat_crew_assignments',   'crew',         'crew_assignment'],
    ['crew_signoffs',           'crew',         'crew_signoff'],
    ['incidents',               'incident',     'incident'],
    ['incident_boats',          'incident',     'incident_boat'],
    ['incident_comments',       'incident',     'incident_comment'],
    ['checklists',              'checklist',    'checklist'],
    ['checklist_completions',   'checklist',    'checklist_completion'],
    ['maintenance_requests',    'maintenance',  'maintenance_request'],
    ['maintenance_comments',    'maintenance',  'maintenance_comment'],
    ['scheduled_maintenance',   'maintenance',  'scheduled_maintenance'],
    ['weather_entries',         'weather',      'weather_entry'],
    ['weather_alerts',          'weather',      'weather_alert']
  ] loop
    if to_regclass('public.' || spec[1]) is null then continue; end if;
    execute format('drop trigger if exists %I on public.%I', spec[1] || '_audit', spec[1]);
    execute format(
      'create trigger %I after insert or update or delete on public.%I '
      'for each row execute function private.audit_row_change(%L, %L)',
      spec[1] || '_audit', spec[1], spec[2], spec[3]);
  end loop;
end $$;

-- Board members already read the log; make sure the index supports the
-- category filter in System Settings > Audit Log.
create index if not exists audit_logs_club_category_idx
  on public.audit_logs (club_id, category, created_at desc);
