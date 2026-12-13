-- Self-service account deletion (Worker /api/account/delete) removes the
-- auth.users row through the Supabase Admin API. members.user_id is
-- "on delete set null", and that referential update ran through
-- members_guard_self_update with no JWT (auth.role() is null), so the guard
-- rejected it and the whole delete failed for every linked member.
--
-- Allow exactly that case: the link is being cleared because the login no
-- longer exists. A signed-in user can't delete auth.users rows, so this opens
-- nothing for them; everything else is unchanged.

create or replace function private.auth_user_exists(uid uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from auth.users where id = uid);
$$;

revoke all on function private.auth_user_exists(uuid) from public, anon;
grant execute on function private.auth_user_exists(uuid) to authenticated, service_role;

create or replace function private.guard_member_self_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if (select auth.role()) = 'service_role' or private.is_web_admin(old.club_id) then
    return new;
  end if;
  -- Login deleted: the FK's ON DELETE SET NULL is unlinking the roster row.
  if old.user_id is not null and new.user_id is null
     and not private.auth_user_exists(old.user_id) then
    return new;
  end if;
  if new.id is distinct from old.id
     or new.club_id is distinct from old.club_id
     or new.user_id is distinct from old.user_id
     or new.first_name is distinct from old.first_name
     or new.last_name is distinct from old.last_name
     or new.email is distinct from old.email
     or new.mobile_number is distinct from old.mobile_number
     or new.member_number is distinct from old.member_number
     or new.membership_status is distinct from old.membership_status
     or new.membership_category is distinct from old.membership_category
     or new.member_tags is distinct from old.member_tags
     or new.clubspot_id is distinct from old.clubspot_id
     or new.clubspot_created_at is distinct from old.clubspot_created_at
     or new.date_of_birth is distinct from old.date_of_birth
     or new.signal_number is distinct from old.signal_number
     or new.is_active is distinct from old.is_active
     or new.last_synced_at is distinct from old.last_synced_at
     or new.created_at is distinct from old.created_at
  then
    raise exception 'members: only profile fields can be changed on your own record'
      using errcode = '42501';
  end if;
  return new;
end;
$$;
