-- Test devices use admin-managed Auth metadata. They must never acquire a
-- membership, even if an administrator submits a role assignment directly.
create function private.reject_test_membership() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select from auth.users where id=new.user_id
      and raw_app_meta_data ? 'raceday_test_device') then
    raise exception 'Simulation accounts cannot join clubs' using errcode='42501';
  end if;
  return new;
end $$;
revoke all on function private.reject_test_membership() from public,anon,authenticated;
create trigger reject_test_membership before insert or update on public.club_memberships
for each row execute function private.reject_test_membership();

-- Do not include test identities in the real applicant queue.
create or replace function public.club_accounts(p_club uuid)
returns table(account_id uuid, address text, assigned public.app_role[])
language sql stable security definer set search_path = '' as $$
  select u.id,u.email::text,coalesce(m.roles,'{}'::public.app_role[])
  from auth.users u
  left join public.club_memberships m on m.user_id=u.id and m.club_id=p_club
  where private.is_web_admin(p_club)
    and exists(select 1 from private.raceday_deployment where club_id=p_club)
    and u.email_confirmed_at is not null and u.deleted_at is null
    and u.email is not null
    and not coalesce(u.raw_app_meta_data ? 'raceday_test_device',false)
  order by m.user_id is not null, lower(u.email)
$$;
