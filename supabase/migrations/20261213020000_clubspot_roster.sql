-- A roster is not a membership grant. Keep household and review data private.
create index members_import_email_idx on public.members(club_id,lower(trim(email)));

create table private.clubspot_roster (
  club_id uuid not null references public.clubs(id) on delete cascade,
  source text not null,
  external_id text not null,
  person jsonb not null,
  review_reason text,
  primary key(club_id,external_id)
);
alter table private.clubspot_roster enable row level security;
revoke all on private.clubspot_roster from public, anon, authenticated;

-- Only the Edge Function supplies an Auth-verified actor. Never return this
-- function's result to the client, or accept a caller-selected club.
create function public.clubspot_roster_config(p_actor uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare club uuid;
begin
  select d.club_id into club from private.raceday_deployment d
    join public.clubs c on c.id=d.club_id and c.is_active
    join public.club_memberships m on m.club_id=d.club_id
    join auth.users u on u.id=m.user_id and u.email_confirmed_at is not null and u.deleted_at is null
    where m.user_id=p_actor and 'web_admin'=any(m.roles);
  if club is null then raise exception 'Admin required' using errcode='42501'; end if;
  return jsonb_build_object('club',club,
    'source',(select nullif(trim(config->>'clubspotClubId'),'') from public.club_integrations
      where club_id=club and provider='clubspot' and enabled),
    'key',private.get_club_integration_secret(club,'clubspot'));
end $$;
revoke all on function public.clubspot_roster_config(uuid) from public,anon,authenticated;
grant execute on function public.clubspot_roster_config(uuid) to service_role;

create function public.import_clubspot_roster(p_actor uuid,p_source text,p_people jsonb,
  p_expected text default null,p_sample boolean default false) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
  cfg jsonb:=public.clubspot_roster_config(p_actor);
  club uuid:=(cfg->>'club')::uuid;
  plan jsonb;
  fingerprint text;
  report jsonb;
begin
  if p_sample is true and p_expected is not null then raise exception 'Preview only'; end if;
  if p_sample is not true and (p_source is null or cfg->>'source' is distinct from p_source
      or nullif(cfg->>'key','') is null or exists(select from private.clubspot_roster
        where club_id=club and source<>p_source)) then raise exception 'Check source'; end if;
  if jsonb_array_length(p_people) is null or jsonb_array_length(p_people) not between 1 and 20000
    or (select count(distinct nullif(row->>'id','')) from jsonb_array_elements(p_people) row)<>jsonb_array_length(p_people)
    then raise exception 'Incomplete roster'; end if;
  -- Serialize confirmed changes and recheck both the source and local matches.
  if p_expected is not null then lock table public.members in share row exclusive mode; end if;
  with incoming as (
    select person,person->>'id' as xid,lower(person->>'email') as address,
      count(*) over(partition by lower(person->>'email')) as copies
    from jsonb_array_elements(p_people) person
  ), classified as (
    select i.*,m.id local_id,m.updated_at,
      case
        when lower(i.person->>'status') is distinct from 'active' then 'Inactive or unknown status'
        when coalesce(i.address,'') !~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$' then 'Missing or invalid email'
        when i.copies>1 then 'Shared email'
        when coalesce(i.person->>'first_name','')='' and coalesce(i.person->>'last_name','')='' then 'Missing name'
        when m.id is not null and not m.is_active then 'Locally disabled'
        when m.id is not null and lower(trim(m.email)) is distinct from i.address then 'Email changed'
        when exists(select from public.members other where other.club_id=club and not p_sample
          and lower(trim(other.email))=i.address and other.id is distinct from m.id) then 'Existing local email'
      end reason,
      case when m.id is null then 'new'
        when (m.first_name,m.last_name,m.mobile_number,m.member_number,m.membership_status,m.membership_category,m.member_tags)
          is distinct from (i.person->>'first_name',i.person->>'last_name',i.person->>'mobile_number',i.person->>'member_number',
          i.person->>'status',i.person->>'category',array(select jsonb_array_elements_text(i.person->'tags')))
          then 'updated' else 'unchanged' end change
    from incoming i left join public.members m on m.club_id=club and m.clubspot_id=i.xid and not p_sample
  )
  select jsonb_agg(to_jsonb(classified) order by xid) into plan from classified;
  fingerprint:=encode(sha256(convert_to(jsonb_build_array(club,p_actor,p_source,plan)::text,'UTF8')),'hex');
  select jsonb_build_object(
    'newCount',count(*) filter(where x->>'reason' is null and x->>'change'='new'),
    'updatedCount',count(*) filter(where x->>'reason' is null and x->>'change'='updated'),
    'unchangedCount',count(*) filter(where x->>'reason' is null and x->>'change'='unchanged'),
    'heldCount',count(*) filter(where x->>'reason' is not null))
  into report from jsonb_array_elements(plan) x;
  if p_expected is null then
    return report || jsonb_build_object('preview',case when not p_sample then fingerprint end,
      'review',coalesce((select jsonb_agg(jsonb_build_object('id',x->>'xid','reason',x->>'reason'))
        from jsonb_array_elements(plan) x where x->>'reason' is not null),'[]'::jsonb));
  end if;
  if p_expected<>fingerprint then raise exception 'Preview expired' using errcode='PT409'; end if;
  delete from private.clubspot_roster where club_id=club;
  insert into private.clubspot_roster(club_id,source,external_id,person,review_reason)
    select club,p_source,x->>'xid',x->'person',x->>'reason' from jsonb_array_elements(plan) x;
  insert into public.members(club_id,clubspot_id,first_name,last_name,email,mobile_number,member_number,
      membership_status,membership_category,member_tags,last_synced_at)
    select club,x->>'xid',p->>'first_name',p->>'last_name',x->>'address',p->>'mobile_number',
      p->>'member_number',p->>'status',p->>'category',array(select jsonb_array_elements_text(p->'tags')),now()
    from jsonb_array_elements(plan) x cross join lateral (select x->'person' p) src
    where x->>'reason' is null and x->>'change'<>'unchanged'
    on conflict(club_id,clubspot_id) do update set
      first_name=excluded.first_name,last_name=excluded.last_name,mobile_number=excluded.mobile_number,
      member_number=excluded.member_number,membership_status=excluded.membership_status,
      membership_category=excluded.membership_category,member_tags=excluded.member_tags,last_synced_at=now();
  insert into public.server_logs(club_id,kind,details) values(club,'member_sync',report);
  return report;
end $$;
revoke all on function public.import_clubspot_roster(uuid,text,jsonb,text,boolean) from public,anon,authenticated;
grant execute on function public.import_clubspot_roster(uuid,text,jsonb,text,boolean) to service_role;

-- Link a single verified applicant only on explicit admin approval.
-- A stale or held roster entry must never cause a duplicate account.
create or replace function public.assign_club_roles(p_club uuid,p_user uuid,p_roles public.app_role[])
returns void language plpgsql security definer set search_path = '' as $$
declare address text; candidate uuid;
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
  if not exists(select from public.members where club_id=p_club and user_id=p_user) then
    select m.id into candidate from public.members m join private.clubspot_roster r
      on r.club_id=m.club_id and r.external_id=m.clubspot_id
      where m.club_id=p_club and m.user_id is null and m.is_active and r.review_reason is null
        and lower(trim(m.email))=lower(trim(address)) and lower(r.person->>'email')=lower(trim(address))
        and (select count(*) from public.members t where t.club_id=p_club and lower(trim(t.email))=lower(trim(address)))=1
      for update of m;
    if candidate is not null then
      update public.members set user_id=p_user where id=candidate;
    elsif exists(select from private.clubspot_roster where club_id=p_club and lower(person->>'email')=lower(trim(address)))
       or exists(select from public.members where club_id=p_club and clubspot_id is not null and lower(trim(email))=lower(trim(address))) then
      raise exception 'Review Clubspot match before approval' using errcode='PT409';
    else
      insert into public.members(club_id,user_id,email) values(p_club,p_user,address);
    end if;
  end if;
  insert into public.club_memberships(club_id,user_id,roles) values(p_club,p_user,p_roles)
    on conflict (club_id,user_id) do update set roles=excluded.roles;
end $$;
