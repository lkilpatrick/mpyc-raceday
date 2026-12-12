-- ════════════════════════════════════════════════════════════════════
-- Core tenancy: clubs, memberships/roles, member roster, settings,
-- integrations, and the helper functions every RLS policy uses.
--
-- Multi-club rule: every app table carries club_id. A signed-in user can
-- only see rows of clubs they belong to (club_memberships), and roles are
-- per club. Roles are never stored on a row the user can edit themselves.
-- ════════════════════════════════════════════════════════════════════

create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated, service_role;

-- ── Enums ────────────────────────────────────────────────────────────
create type public.app_role as enum ('web_admin', 'club_board', 'rc_chair', 'skipper', 'crew');

-- ── updated_at trigger ──────────────────────────────────────────────
create or replace function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- ── Clubs ────────────────────────────────────────────────────────────
create table public.clubs (
  id            uuid primary key default gen_random_uuid(),
  slug          text not null unique check (slug ~ '^[a-z0-9-]+$'),
  name          text not null,
  short_name    text not null,
  timezone      text not null default 'America/Los_Angeles',
  home_lat      double precision,
  home_lon      double precision,
  -- colours, logo paths, burgee, etc. (non-secret, client-visible)
  branding      jsonb not null default '{}'::jsonb,
  is_active     boolean not null default true,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now()
);
create trigger clubs_updated_at before update on public.clubs
  for each row execute function private.set_updated_at();

-- ── Club memberships: the ONLY source of roles ──────────────────────
create table public.club_memberships (
  club_id     uuid not null references public.clubs(id) on delete cascade,
  user_id     uuid not null references auth.users(id) on delete cascade,
  roles       public.app_role[] not null default array['crew']::public.app_role[],
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  primary key (club_id, user_id)
);
create index club_memberships_user_idx on public.club_memberships (user_id);
create trigger club_memberships_updated_at before update on public.club_memberships
  for each row execute function private.set_updated_at();

-- ── Helper functions (security definer so policies can read memberships
--    without recursing into club_memberships' own RLS) ──────────────────
create or replace function private.is_club_member(p_club uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.club_memberships m
    where m.club_id = p_club and m.user_id = (select auth.uid())
  );
$$;

create or replace function private.has_role(p_club uuid, p_role public.app_role)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.club_memberships m
    where m.club_id = p_club
      and m.user_id = (select auth.uid())
      and p_role = any (m.roles)
  );
$$;

create or replace function private.has_any_role(p_club uuid, p_roles public.app_role[])
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.club_memberships m
    where m.club_id = p_club
      and m.user_id = (select auth.uid())
      and m.roles && p_roles
  );
$$;

-- Mirrors of the old Firestore rule helpers.
create or replace function private.is_web_admin(p_club uuid)
returns boolean language sql stable set search_path = ''
as $$ select private.has_role(p_club, 'web_admin'); $$;

create or replace function private.is_board(p_club uuid)
returns boolean language sql stable set search_path = ''
as $$ select private.has_any_role(p_club, array['web_admin','club_board']::public.app_role[]); $$;

create or replace function private.is_rc(p_club uuid)
returns boolean language sql stable set search_path = ''
as $$ select private.has_any_role(p_club, array['web_admin','rc_chair']::public.app_role[]); $$;

create or replace function private.is_rc_or_skipper(p_club uuid)
returns boolean language sql stable set search_path = ''
as $$ select private.has_any_role(p_club, array['web_admin','rc_chair','skipper']::public.app_role[]); $$;

revoke all on all functions in schema private from public;
grant execute on all functions in schema private to authenticated, service_role;

-- Client-callable: which clubs am I in, and with what roles?
create or replace function public.my_memberships()
returns table (club_id uuid, slug text, name text, roles public.app_role[])
language sql
stable
security invoker
set search_path = ''
as $$
  select c.id, c.slug, c.name, m.roles
  from public.club_memberships m
  join public.clubs c on c.id = m.club_id
  where m.user_id = (select auth.uid());
$$;

-- ── Member roster (synced from Clubspot; a member may or may not have
--    an app login yet) ─────────────────────────────────────────────────
create table public.members (
  id                      uuid primary key default gen_random_uuid(),
  club_id                 uuid not null references public.clubs(id) on delete cascade,
  user_id                 uuid references auth.users(id) on delete set null,
  first_name              text not null default '',
  last_name               text not null default '',
  email                   text,
  mobile_number           text,
  member_number           text,
  membership_status       text,
  membership_category     text,
  member_tags             text[] not null default '{}',
  clubspot_id             text,
  clubspot_created_at     timestamptz,
  date_of_birth           date,
  signal_number           text,
  boat_name               text,
  sail_number             text,
  boat_class              text,
  phrf_rating             integer,
  emergency_contact_name  text,
  emergency_contact_phone text,
  profile_photo_url       text,
  boat_photo_url          text,
  app_mode                text,
  notifications_enabled   boolean not null default true,
  is_active               boolean not null default true,
  last_synced_at          timestamptz,
  last_login_at           timestamptz,
  created_at              timestamptz not null default now(),
  updated_at              timestamptz not null default now(),
  unique (club_id, user_id),
  unique (club_id, clubspot_id)
);
create index members_club_idx on public.members (club_id, last_name, first_name);
create index members_user_idx on public.members (user_id);
create index members_email_idx on public.members (club_id, lower(email));
create trigger members_updated_at before update on public.members
  for each row execute function private.set_updated_at();

-- A member may edit only a handful of profile fields on their own row.
-- Everything else (identity, link to login, club, roster data) is
-- admin/server only. Enforced by trigger because RLS can't compare
-- old vs new column values.
create or replace function private.guard_member_self_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if (select auth.role()) = 'service_role' or private.is_web_admin(old.club_id) then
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
create trigger members_guard_self_update before update on public.members
  for each row execute function private.guard_member_self_update();

-- ── Club settings (non-secret key/value, replaces /settings/*) ─────────
create table public.club_settings (
  club_id     uuid not null references public.clubs(id) on delete cascade,
  key         text not null,
  value       jsonb not null default '{}'::jsonb,
  updated_by  uuid references auth.users(id) on delete set null,
  updated_at  timestamptz not null default now(),
  primary key (club_id, key)
);
create trigger club_settings_updated_at before update on public.club_settings
  for each row execute function private.set_updated_at();

-- ── Club integrations (Clubspot, Twilio, ...). Non-secret config is
--    readable by club admins; the secret lives in Supabase Vault and is
--    only readable by service_role (Edge Functions). ───────────────────
create table public.club_integrations (
  club_id     uuid not null references public.clubs(id) on delete cascade,
  provider    text not null check (provider in ('clubspot', 'twilio', 'openweather', 'email')),
  config      jsonb not null default '{}'::jsonb,   -- e.g. {"clubspotClubId": "..."}
  secret_id   uuid,                                 -- vault.secrets.id, never exposed
  enabled     boolean not null default true,
  updated_at  timestamptz not null default now(),
  primary key (club_id, provider)
);
create trigger club_integrations_updated_at before update on public.club_integrations
  for each row execute function private.set_updated_at();

-- Store/replace an integration secret (web admins only). The secret
-- text goes straight to Vault; only its id is kept on the row.
create or replace function public.set_club_integration_secret(
  p_club uuid, p_provider text, p_secret text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_existing uuid;
  v_name text := format('club:%s:%s', p_club, p_provider);
begin
  if not private.is_web_admin(p_club) and (select auth.role()) <> 'service_role' then
    raise exception 'not allowed' using errcode = '42501';
  end if;

  insert into public.club_integrations (club_id, provider)
  values (p_club, p_provider)
  on conflict (club_id, provider) do nothing;

  select secret_id into v_existing
  from public.club_integrations
  where club_id = p_club and provider = p_provider;

  if v_existing is null then
    v_existing := vault.create_secret(p_secret, v_name);
    update public.club_integrations set secret_id = v_existing
    where club_id = p_club and provider = p_provider;
  else
    perform vault.update_secret(v_existing, p_secret, v_name);
  end if;
end;
$$;
revoke all on function public.set_club_integration_secret(uuid, text, text) from public, anon;
grant execute on function public.set_club_integration_secret(uuid, text, text) to authenticated, service_role;

-- Edge Functions read the secret with the service role.
create or replace function private.get_club_integration_secret(p_club uuid, p_provider text)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select ds.decrypted_secret
  from public.club_integrations ci
  join vault.decrypted_secrets ds on ds.id = ci.secret_id
  where ci.club_id = p_club and ci.provider = p_provider and ci.enabled
    -- secret_id is admin-editable, so also require the Vault secret to be
    -- the one named for this club+provider (no pointing at another club's).
    and ds.name = format('club:%s:%s', ci.club_id, ci.provider);
$$;
revoke all on function private.get_club_integration_secret(uuid, text) from public, authenticated;
grant execute on function private.get_club_integration_secret(uuid, text) to service_role;

-- ── RLS ──────────────────────────────────────────────────────────────
alter table public.clubs              enable row level security;
alter table public.club_memberships   enable row level security;
alter table public.members            enable row level security;
alter table public.club_settings      enable row level security;
alter table public.club_integrations  enable row level security;

-- clubs: members see their clubs; web admins edit their club.
-- Creating clubs is a service-role (operator) action.
create policy clubs_select on public.clubs for select to authenticated
  using (private.is_club_member(id));
create policy clubs_update on public.clubs for update to authenticated
  using (private.is_web_admin(id)) with check (private.is_web_admin(id));

-- club_memberships: you see your own; web admins see and manage all in
-- their club. Users can never grant themselves roles.
create policy club_memberships_select on public.club_memberships for select to authenticated
  using (user_id = (select auth.uid()) or private.is_web_admin(club_id));
create policy club_memberships_insert on public.club_memberships for insert to authenticated
  with check (private.is_web_admin(club_id));
create policy club_memberships_update on public.club_memberships for update to authenticated
  using (private.is_web_admin(club_id)) with check (private.is_web_admin(club_id));
create policy club_memberships_delete on public.club_memberships for delete to authenticated
  using (private.is_web_admin(club_id));

-- members: club members read; own-row profile edits (guard trigger
-- limits columns); web admins full CRUD.
create policy members_select on public.members for select to authenticated
  using (private.is_club_member(club_id));
create policy members_update_self on public.members for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy members_admin_insert on public.members for insert to authenticated
  with check (private.is_web_admin(club_id));
create policy members_admin_update on public.members for update to authenticated
  using (private.is_web_admin(club_id)) with check (private.is_web_admin(club_id));
create policy members_admin_delete on public.members for delete to authenticated
  using (private.is_web_admin(club_id));

-- club_settings: members read, web admins write.
create policy club_settings_select on public.club_settings for select to authenticated
  using (private.is_club_member(club_id));
create policy club_settings_write on public.club_settings for all to authenticated
  using (private.is_web_admin(club_id)) with check (private.is_web_admin(club_id));

-- club_integrations: web admins only (and secret_id is useless without
-- service_role access to Vault).
create policy club_integrations_admin on public.club_integrations for all to authenticated
  using (private.is_web_admin(club_id)) with check (private.is_web_admin(club_id));
