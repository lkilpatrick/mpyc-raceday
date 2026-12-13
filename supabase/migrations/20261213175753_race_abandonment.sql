-- ════════════════════════════════════════════════════════════════════
-- Abandoning a race (RRS 32, N flag) cancels it for every role.
--
-- * race_starts.is_abandoned marks the start the abandoned race used, like
--   is_general_recall and is_postponed do for recalls and postponements.
-- * A race stays abandoned until someone reopens it on purpose: Undo
--   Abandon and Reset clear abandoned_at in the same update. A late write
--   from another phone (a start gun that lands after the abandon) cannot
--   set it running again.
-- * Finishes are refused for an abandoned race and for a recalled,
--   postponed or abandoned start.
-- ════════════════════════════════════════════════════════════════════

alter table public.race_starts
  add column if not exists is_abandoned boolean not null default false;

create or replace function private.keep_race_abandoned()
returns trigger language plpgsql set search_path = ''
as $$
begin
  if old.session_status = 'abandoned'
     and new.session_status is distinct from 'abandoned'
     and new.abandoned_at is not null then
    new.session_status := old.session_status;
    new.started_at := old.started_at;
    new.start_method := old.start_method;
    new.race_start_id := old.race_start_id;
  end if;
  return new;
end;
$$;

drop trigger if exists race_events_keep_abandoned on public.race_events;
create trigger race_events_keep_abandoned before update on public.race_events
  for each row execute function private.keep_race_abandoned();

create or replace function private.refuse_closed_finish()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if exists (select 1 from public.race_events e
             where e.id = new.event_id and e.session_status = 'abandoned')
     or exists (select 1 from public.race_starts s
                where s.id = new.race_start_id
                  and (s.is_abandoned or s.is_general_recall or s.is_postponed)) then
    raise exception 'This race was abandoned, recalled or postponed: finishes are closed'
      using errcode = 'check_violation';
  end if;
  return new;
end;
$$;

drop trigger if exists finish_records_open_race on public.finish_records;
create trigger finish_records_open_race before insert on public.finish_records
  for each row execute function private.refuse_closed_finish();

-- ── Cancel and reset ────────────────────────────────────────────────
-- Puts a race back to a clean setup state, mainly for testing: every start,
-- finish, broadcast, recall notice and track from the run is deleted and
-- the session goes back to setup. Check-ins are kept unless
-- p_clear_checkins. The app abandons the race first, so every phone stops
-- its sequence, finishing and tracking and the fleet is told.
create or replace function public.reset_race_event(p_event uuid, p_clear_checkins boolean default false)
returns void
language plpgsql security definer set search_path = ''
as $$
begin
  if p_event is null or not private.is_rc_for_event(p_event) then
    raise exception 'Only the race committee can reset this race'
      using errcode = 'insufficient_privilege';
  end if;

  update public.race_events set
    session_status = 'setup',
    race_start_id = null,
    started_at = null,
    start_method = null,
    abandoned_at = null,
    abandoned_reason = null,
    finalized_at = null,
    clubspot_ready = false,
    checkins_closed = false
  where id = p_event;

  delete from public.finish_records where event_id = p_event;
  delete from public.race_starts where event_id = p_event;
  delete from public.fleet_broadcasts where event_id = p_event;
  delete from public.fleet_notifications where event_id = p_event;
  delete from public.live_positions where event_id = p_event;
  delete from public.track_points where event_id = p_event;
  delete from public.race_tracks where event_id = p_event;
  if p_clear_checkins then
    delete from public.boat_checkins where event_id = p_event;
  end if;
end;
$$;

revoke all on function public.reset_race_event(uuid, boolean) from public, anon;
grant execute on function public.reset_race_event(uuid, boolean) to authenticated;
