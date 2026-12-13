-- Only one opt-in event per deployment. Never expose the raw GPS tables.
create table private.race_broadcast (
  club_id uuid primary key references public.clubs(id) on delete cascade,
  event_id uuid not null references public.race_events(id) on delete cascade,
  enabled_at timestamptz not null default clock_timestamp(),
  salt uuid not null default gen_random_uuid(),
  title text not null,
  marks jsonb not null
);
alter table private.race_broadcast enable row level security;
revoke all on private.race_broadcast from public, anon, authenticated;

-- Device time alone is not authoritative. Old rows are deliberately ineligible.
alter table public.track_points add column received_at timestamptz;
create function private.stamp_track_receipt() returns trigger
language plpgsql set search_path = '' as $$
begin
  new.received_at := clock_timestamp();
  return new;
end $$;
create trigger stamp_track_receipt before insert or update on public.track_points
for each row execute function private.stamp_track_receipt();
create index track_points_broadcast_idx on public.track_points(event_id,received_at);

-- No argument change means read status. Replacing a broadcast rotates aliases.
create function public.manage_race_broadcast(p_event uuid, p_enable boolean default null)
returns boolean language plpgsql security definer set search_path = '' as $$
declare e public.race_events%rowtype;
begin
  select ev.* into e from public.race_events ev
    join private.raceday_deployment d on d.club_id=ev.club_id
    where ev.id=p_event and private.is_rc(ev.club_id);
  if not found then raise exception 'Not allowed' using errcode='42501'; end if;
  if p_enable then
    insert into private.race_broadcast(club_id,event_id,title,marks)
    select e.club_id,e.id,left(e.name,90),coalesce((
      select jsonb_agg(jsonb_build_object('code',left(m.code,8),'lat',m.latitude,'lon',m.longitude) order by s.n)
      from public.courses c cross join lateral jsonb_array_elements(c.sequence) with ordinality s(item,n)
      join public.marks m on m.club_id=c.club_id and m.code=s.item->>'markCode'
      where c.id=e.course_id and c.club_id=e.club_id and m.latitude is not null and m.longitude is not null
    ),'[]'::jsonb)
    on conflict(club_id) do update set event_id=excluded.event_id, enabled_at=excluded.enabled_at,
      salt=excluded.salt, title=excluded.title, marks=excluded.marks;
  elsif p_enable is false then
    delete from private.race_broadcast where club_id=e.club_id and event_id=e.id;
  end if;
  return exists(select from private.race_broadcast where event_id=e.id and enabled_at>statement_timestamp()-interval '12 hours');
end $$;
revoke all on function public.manage_race_broadcast(uuid,boolean) from public,anon;
grant execute on function public.manage_race_broadcast(uuid,boolean) to authenticated;

-- Neither browser clocks nor request parameters can move the cutoff.
create function public.public_race_display() returns jsonb
language sql stable security definer set search_path = '' as $$
with broadcast as (
  select b.*,c.short_name,statement_timestamp()-interval '5 minutes' as cutoff
  from private.race_broadcast b
  join private.raceday_deployment d on d.club_id=b.club_id
  join public.clubs c on c.id=d.club_id and c.is_active
  join public.race_events e on e.id=b.event_id and e.club_id=b.club_id
  where b.enabled_at>statement_timestamp()-interval '12 hours'
    and e.status <> 'cancelled' and e.session_status <> 'abandoned'
), samples as (
  select left(md5(b.salt::text||p.boat_key),5) as alias,
    p.lat,p.lon,p.speed_kts,p.heading,p.recorded_at,p.id,b.cutoff
  from broadcast b join public.track_points p
    on p.event_id=b.event_id and p.club_id=b.club_id
  where p.received_at between b.enabled_at and b.cutoff
    and p.recorded_at between greatest(b.enabled_at,b.cutoff-interval '3 minutes') and b.cutoff
    and p.lat between -90 and 90 and p.lon between -180 and 180
), fleet as (
  select alias, (array_agg(lat order by recorded_at desc,id desc))[1] lat,
    (array_agg(lon order by recorded_at desc,id desc))[1] lon,
    (array_agg(speed_kts order by recorded_at desc,id desc))[1] speed,
    (array_agg(heading order by recorded_at desc,id desc))[1] heading,
    max(recorded_at)<cutoff-interval '45 seconds' stale,
    jsonb_agg(jsonb_build_array(lat,lon) order by recorded_at,id) trail
  from samples group by alias,cutoff
)
select jsonb_build_object('club',short_name,'title',title,'marks',marks,'asOf',cutoff,'delay',300,
  'boats',coalesce((select jsonb_agg(jsonb_build_object('id',alias,'lat',lat,'lon',lon,
    'speed',case when speed between 0 and 150 then speed end,
    'heading',case when heading between 0 and 360 then heading end,
    'stale',stale,'trail',trail) order by alias) from fleet),'[]'::jsonb))
from broadcast;
$$;
revoke all on function public.public_race_display() from public;
grant execute on function public.public_race_display() to anon,authenticated;
