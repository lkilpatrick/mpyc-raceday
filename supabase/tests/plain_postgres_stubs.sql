-- Stubs so supabase/tests/*.sql run on a plain supabase/postgres:17.4.1.054
-- container (no GoTrue/Realtime/Storage services). Load this first, then
-- every migration in order, then a test. Never run against a real project.
alter table auth.users add column if not exists email_confirmed_at timestamptz;
alter table auth.users add column if not exists deleted_at timestamptz;
alter table auth.users add column if not exists raw_user_meta_data jsonb;
alter table auth.users add column if not exists aud text;
create or replace function auth.uid() returns uuid language sql stable as $$
  select nullif(coalesce(current_setting('request.jwt.claims', true)::jsonb->>'sub', current_setting('request.jwt.claim.sub', true)), '')::uuid $$;
create or replace function auth.jwt() returns jsonb language sql stable as $$
  select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb $$;
create schema if not exists realtime;
create table if not exists realtime.messages (id bigserial, topic text, extension text, payload jsonb, event text, private boolean);
create or replace function realtime.topic() returns text language sql as $$ select ''::text $$;
create or replace function realtime.send(payload jsonb, event text, topic text, private boolean default true) returns void language sql as $$ select $$;
alter table storage.buckets add column if not exists public boolean default false, add column if not exists file_size_limit bigint, add column if not exists allowed_mime_types text[];
alter table storage.objects add column if not exists owner_id text;
create or replace function auth.role() returns text language sql stable as $$
  select nullif(coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb->>'role', current_setting('request.jwt.claim.role', true)), '') $$;
create or replace function auth.uid() returns uuid language sql stable as $$
  select nullif(coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb->>'sub', current_setting('request.jwt.claim.sub', true)), '')::uuid $$;
