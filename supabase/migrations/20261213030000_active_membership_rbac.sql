-- Suspension preserves assigned roles for reactivation. Removing the link
-- permanently removes the grant. A roster row alone never confers access.
create function private.active_roles(p_club uuid, p_user uuid)
returns public.app_role[] language sql stable security definer set search_path = '' as $$
  select g.roles
  from public.club_memberships g
  join public.clubs c on c.id=g.club_id and c.is_active
  left join public.members m on m.club_id=g.club_id and m.user_id=g.user_id
  where g.club_id=p_club and g.user_id=p_user and coalesce(m.is_active,true)
$$;
revoke all on function private.active_roles(uuid,uuid) from public, anon, authenticated;

create or replace function private.is_club_member(p_club uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select private.active_roles(p_club,(select auth.uid())) is not null
$$;
create or replace function private.has_role(p_club uuid, p_role public.app_role)
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(p_role = any(private.active_roles(p_club,(select auth.uid()))),false)
$$;
create or replace function private.has_any_role(p_club uuid, p_roles public.app_role[])
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce(private.active_roles(p_club,(select auth.uid())) && p_roles,false)
$$;

-- Route all client role changes through assign_club_roles. It verifies the
-- applicant, excludes self-edits, checks the deployment and handles revocation.
drop policy club_memberships_insert on public.club_memberships;
drop policy club_memberships_update on public.club_memberships;
drop policy club_memberships_delete on public.club_memberships;
alter policy club_memberships_select on public.club_memberships using (
  private.is_web_admin(club_id) or (user_id=(select auth.uid()) and private.is_club_member(club_id))
);

create function private.guard_roster_access() returns trigger
language plpgsql security definer set search_path='' as $$
declare unlinked boolean := tg_op='DELETE';
begin
  if old.user_id is null then return null; end if;
  if tg_op='UPDATE' then
    unlinked := new.user_id is distinct from old.user_id or new.club_id<>old.club_id;
    if not unlinked and new.is_active then return null; end if;
  end if;
  if old.user_id=auth.uid() and auth.role()='authenticated' then
    raise exception 'Cannot disable your own club access' using errcode='42501';
  end if;
  if unlinked then
    delete from public.club_memberships where club_id=old.club_id and user_id=old.user_id;
  end if;
  return null;
end $$;
revoke all on function private.guard_roster_access() from public, anon, authenticated;
create trigger guard_roster_access after update of user_id,club_id,is_active or delete
on public.members for each row execute function private.guard_roster_access();

-- An old duty slot may outlive approval. Check the same club at every join.
create or replace function private.on_rc_duty(p_event uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select from public.event_crew_slots s
    join public.race_events e on e.id=s.event_id and e.club_id=s.club_id
    join public.members m on m.id=s.member_id and m.club_id=s.club_id
    where s.event_id=p_event and s.status<>'declined'
      and m.user_id=(select auth.uid()) and private.is_club_member(s.club_id)
  )
$$;
create or replace function private.on_rc_duty_today(p_club uuid)
returns boolean language sql stable security definer set search_path = '' as $$
  select private.is_club_member(p_club) and exists (
    select from public.event_crew_slots s
    join public.members m on m.id=s.member_id and m.club_id=s.club_id
    join public.race_events e on e.id=s.event_id and e.club_id=s.club_id
    join public.clubs c on c.id=e.club_id
    where s.club_id=p_club and s.status<>'declined'
      and m.user_id=(select auth.uid())
      and e.event_date=(now() at time zone c.timezone)::date
  )
$$;

-- Scope owner exceptions (such as one's own track) to current club members.
do $$
declare t text;
begin
  foreach t in array array['members','live_positions','track_points','race_tracks',
    'broadcast_acks','crew_signoffs','chat_messages','maintenance_comments',
    'incident_comments','user_profiles','race_starts','finish_records','boat_checkins',
    'checklist_completions','fleet_broadcasts']
  loop
    execute format('create policy require_membership on public.%I as restrictive
      for all to authenticated using (private.is_club_member(club_id))
      with check (private.is_club_member(club_id))',t);
  end loop;
end $$;


create or replace function public.respond_to_crew_slot(
  p_slot uuid, p_status public.confirmation_status, p_decline_reason text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.event_crew_slots s
     set status = p_status,
         confirmed_at = case when p_status = 'confirmed' then now() else null end,
         decline_reason = case when p_status = 'declined' then p_decline_reason else null end
   where private.is_club_member(s.club_id) and s.id = p_slot
     and s.member_id in (select m.id from public.members m
                         where m.user_id = (select auth.uid()) and m.club_id = s.club_id);
  if not found then
    raise exception 'slot not found or not assigned to you' using errcode = '42501';
  end if;
end;
$$;

create or replace function public.respond_to_boat_crew_assignment(
  p_assignment uuid, p_status public.confirmation_status
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.boat_crew_assignments a
     set status = p_status
   where private.is_club_member(a.club_id) and a.id = p_assignment and a.crew_user_id = (select auth.uid());
  if not found then
    raise exception 'assignment not found or not yours' using errcode = '42501';
  end if;
end;
$$;

create or replace function public.clubspot_roster_config(p_actor uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare club uuid;
begin
  select d.club_id into club from private.raceday_deployment d
    join public.clubs c on c.id=d.club_id and c.is_active
    join auth.users u on u.id=p_actor and u.email_confirmed_at is not null and u.deleted_at is null
    where 'web_admin'=any(private.active_roles(d.club_id,p_actor));
  if club is null then raise exception 'Admin required' using errcode='42501'; end if;
  return jsonb_build_object('club',club,
    'source',(select nullif(trim(config->>'clubspotClubId'),'') from public.club_integrations
      where club_id=club and provider='clubspot' and enabled),
    'key',private.get_club_integration_secret(club,'clubspot'));
end $$;
