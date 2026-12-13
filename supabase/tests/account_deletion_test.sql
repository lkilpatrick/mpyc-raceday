-- Run after migrations in an isolated DB only.
-- Expect: NOTICE  ACCOUNT DELETION TESTS: N passed, 0 failed
-- Mirrors what the Worker's /api/account/delete does: the Admin API deletes
-- the auth.users row with no end-user JWT.
begin;
do $test$
declare
  club uuid := gen_random_uuid();
  gone uuid := gen_random_uuid();
  stays uuid := gen_random_uuid();
  passed int := 0;
  failures text[] := '{}';
begin
  insert into public.clubs(id, slug, name, short_name) values (club, 'acctdel-' || club, 'Account deletion test', 'TEST');
  insert into auth.users(id, email, role, aud)
    values (gone, gone || '@example.invalid', 'authenticated', 'authenticated'),
           (stays, stays || '@example.invalid', 'authenticated', 'authenticated');
  insert into public.members(club_id, user_id, first_name, last_name, email)
    values (club, gone, 'Gone', 'Member', gone || '@example.invalid'),
           (club, stays, 'Stays', 'Member', stays || '@example.invalid');
  insert into public.club_memberships(club_id, user_id, roles) values (club, gone, '{skipper}'), (club, stays, '{skipper}');

  -- 1. a signed-in member still can't unlink their own roster row
  perform set_config('request.jwt.claims', json_build_object('sub', stays, 'role', 'authenticated')::text, true);
  begin
    update public.members set user_id = null where user_id = stays;
    failures := failures || 'member unlinked own roster row';
  exception when others then
    passed := passed + 1;
  end;
  perform set_config('request.jwt.claims', '', true);

  -- 2. deleting the login (no JWT, as the Admin API does) succeeds
  begin
    delete from auth.users where id = gone;
    passed := passed + 1;
  exception when others then
    failures := failures || ('auth user delete failed: ' || sqlerrm);
  end;

  -- 3. the club's roster row stays, unlinked
  if exists (select 1 from public.members where club_id = club and first_name = 'Gone' and user_id is null) then
    passed := passed + 1; else failures := failures || 'roster row not unlinked'; end if;

  -- 4. club access (roles) is gone
  if not exists (select 1 from public.club_memberships where user_id = gone) then
    passed := passed + 1; else failures := failures || 'membership not removed'; end if;

  -- 5. other members are untouched
  if exists (select 1 from public.members where user_id = stays)
     and exists (select 1 from public.club_memberships where user_id = stays) then
    passed := passed + 1; else failures := failures || 'other member changed'; end if;

  if array_length(failures, 1) > 0 then
    raise exception 'ACCOUNT DELETION TESTS: % passed, % failed%', passed, array_length(failures, 1),
      E'\n  - ' || array_to_string(failures, E'\n  - ');
  end if;
  raise notice 'ACCOUNT DELETION TESTS: % passed, 0 failed', passed;
end
$test$;
rollback;
