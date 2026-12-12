-- Private buckets for club files. Object paths start with the club id:
--   photos/<club_id>/boats/<member_id>.jpg, attachments/<club_id>/incidents/...
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('photos', 'photos', false, 10485760, array['image/jpeg','image/png','image/webp','image/heic']),
  ('attachments', 'attachments', false, 26214400, null)
on conflict (id) do nothing;

create or replace function private.storage_club(p_name text)
returns uuid
language sql
immutable
set search_path = ''
as $$
  select case
    when (storage.foldername(p_name))[1] ~ '^[0-9a-f-]{36}$'
    then ((storage.foldername(p_name))[1])::uuid
  end
$$;

create policy club_files_select on storage.objects
  for select to authenticated
  using (bucket_id in ('photos','attachments')
         and private.is_club_member(private.storage_club(name)));

create policy club_files_insert on storage.objects
  for insert to authenticated
  with check (bucket_id in ('photos','attachments')
              and private.is_club_member(private.storage_club(name)));

create policy club_files_update on storage.objects
  for update to authenticated
  using (bucket_id in ('photos','attachments')
         and (owner_id = (select auth.uid())::text
              or private.is_web_admin(private.storage_club(name))))
  with check (bucket_id in ('photos','attachments')
              and private.is_club_member(private.storage_club(name)));

create policy club_files_delete on storage.objects
  for delete to authenticated
  using (bucket_id in ('photos','attachments')
         and (owner_id = (select auth.uid())::text
              or private.is_web_admin(private.storage_club(name))));
