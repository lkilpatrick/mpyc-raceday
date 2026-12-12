-- One Supabase project serves one club. Only the database owner provisions
-- the club binding and the optional, one-time first administrator address.
create table private.raceday_deployment (
  singleton boolean primary key default true check (singleton),
  club_id uuid not null references public.clubs(id),
  first_admin_email text
);
revoke all on private.raceday_deployment from public, anon, authenticated;
alter table private.raceday_deployment enable row level security;
alter table public.club_memberships alter column roles set default '{}';
revoke execute on function public.join_club_as_viewer(text) from public, anon, authenticated;
update public.club_settings set value = value || '{"open_join":false}'::jsonb
where key = 'viewing';

-- Never trust user-supplied metadata, including signup form fields.
create function public.claim_initial_admin(p_slug text)
returns boolean language plpgsql security definer set search_path = '' as $$
declare
  target uuid;
  address text;
begin
  select u.email into address from auth.users u where u.id = auth.uid()
    and u.email_confirmed_at is not null and u.deleted_at is null;
  if address is null then return false; end if;
  update private.raceday_deployment d set first_admin_email = null
    from public.clubs c where c.id = d.club_id and c.slug = p_slug and c.is_active
    and lower(d.first_admin_email) = lower(address)
    and not exists (select 1 from public.club_memberships m
      where m.club_id=c.id and 'web_admin'=any(m.roles))
    returning d.club_id into target;
  if target is null then return false; end if;
  insert into public.club_memberships(club_id,user_id,roles)
    values (target,auth.uid(),'{web_admin}')
    on conflict (club_id,user_id) do update set roles=excluded.roles;
  insert into public.members(club_id,user_id,email) values(target,auth.uid(),address)
    on conflict (club_id,user_id) do nothing;
  return true;
end;
$$;

-- Only the bound club's admins can see verified applicants.
create function public.club_accounts(p_club uuid)
returns table(account_id uuid, address text, assigned public.app_role[])
language sql stable security definer set search_path = '' as $$
  select u.id,u.email::text,coalesce(m.roles,'{}'::public.app_role[])
  from auth.users u
  left join public.club_memberships m on m.user_id=u.id and m.club_id=p_club
  where private.is_web_admin(p_club)
    and exists(select 1 from private.raceday_deployment where club_id=p_club)
    and u.email_confirmed_at is not null and u.deleted_at is null
    and u.email is not null
  order by m.user_id is not null, lower(u.email)
$$;

create function public.assign_club_roles(p_club uuid,p_user uuid,p_roles public.app_role[])
returns void language plpgsql security definer set search_path = '' as $$
declare address text;
begin
  if not private.is_web_admin(p_club) or p_user=auth.uid()
    or not exists(select 1 from private.raceday_deployment where club_id=p_club)
    or p_roles is null or array_position(p_roles,null) is not null then
    raise exception 'Not allowed' using errcode='42501';
  end if;
  select email into address from auth.users where id=p_user
    and email_confirmed_at is not null and deleted_at is null;
  if address is null then raise exception 'Verified account required'; end if;
  if cardinality(p_roles)=0 then
    delete from public.club_memberships where club_id=p_club and user_id=p_user;
    return;
  end if;
  insert into public.club_memberships(club_id,user_id,roles) values(p_club,p_user,p_roles)
    on conflict (club_id,user_id) do update set roles=excluded.roles;
  insert into public.members(club_id,user_id,email) values(p_club,p_user,address)
    on conflict (club_id,user_id) do nothing;
end;
$$;
revoke all on function public.claim_initial_admin(text), public.club_accounts(uuid),
  public.assign_club_roles(uuid,uuid,public.app_role[]) from public,anon;
grant execute on function public.claim_initial_admin(text), public.club_accounts(uuid),
  public.assign_club_roles(uuid,uuid,public.app_role[]) to authenticated;
