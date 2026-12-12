-- Applied by the Supabase thread, then disabled by the next migration:
-- linking a roster record by confirmed email and adding a no-role membership
-- bypassed the club-admin approval model in club_signup. Kept for history.
-- See 20261212215121_disable_claim_my_membership.sql.
create or replace function public.claim_my_membership(p_slug text)
returns table (club_id uuid, member_id uuid)
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := (select auth.uid());
  v_email text;
  v_club uuid;
  v_member uuid;
  v_open boolean;
begin
  if v_uid is null then
    raise exception 'not signed in' using errcode = '28000';
  end if;
  select id into v_club from public.clubs where slug = p_slug and is_active;
  if v_club is null then
    raise exception 'unknown club' using errcode = 'P0002';
  end if;

  select lower(u.email) into v_email
    from auth.users u where u.id = v_uid and u.email_confirmed_at is not null;

  select m.id into v_member from public.members m
    where m.club_id = v_club and m.user_id = v_uid;

  if v_member is null and v_email is not null then
    update public.members m
       set user_id = v_uid, last_login_at = now()
     where m.id = (
       select m2.id from public.members m2
        where m2.club_id = v_club and m2.user_id is null and lower(m2.email) = v_email
        order by m2.is_active desc, m2.created_at
        limit 1)
    returning m.id into v_member;
  elsif v_member is not null then
    update public.members m set last_login_at = now() where m.id = v_member;
  end if;

  if v_member is null then
    select coalesce((s.value ->> 'open_join')::boolean, true) into v_open
      from public.club_settings s where s.club_id = v_club and s.key = 'viewing';
    if v_open is false then
      return query select v_club, null::uuid;
      return;
    end if;
  end if;

  insert into public.club_memberships (club_id, user_id, roles)
  values (v_club, v_uid, '{}')
  on conflict do nothing;

  return query select v_club, v_member;
end;
$$;
revoke all on function public.claim_my_membership(text) from public, anon;
grant execute on function public.claim_my_membership(text) to authenticated;
