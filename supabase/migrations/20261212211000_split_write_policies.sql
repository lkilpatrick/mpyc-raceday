-- ════════════════════════════════════════════════════════════════════
-- Performance tidy-up from the Supabase advisor:
--  * "FOR ALL" write policies also apply to SELECT, so every read ran
--    two policies. Split each into INSERT / UPDATE / DELETE with the same
--    expressions (behaviour unchanged).
--  * Merge the two members UPDATE policies into one.
--  * Index the two remaining unindexed foreign keys.
-- ════════════════════════════════════════════════════════════════════
do $$
declare
  p record;
begin
  for p in
    select tablename, policyname, qual, with_check
    from pg_policies
    where schemaname = 'public' and cmd = 'ALL'
      and tablename not in ('club_integrations', 'push_tokens')  -- single-policy tables, no overlap
  loop
    execute format('drop policy %I on public.%I', p.policyname, p.tablename);
    execute format('create policy %I on public.%I for insert to authenticated with check (%s)',
                   p.policyname || '_ins', p.tablename, coalesce(p.with_check, p.qual));
    execute format('create policy %I on public.%I for update to authenticated using (%s) with check (%s)',
                   p.policyname || '_upd', p.tablename, p.qual, coalesce(p.with_check, p.qual));
    execute format('create policy %I on public.%I for delete to authenticated using (%s)',
                   p.policyname || '_del', p.tablename, p.qual);
  end loop;
end $$;

drop policy members_update_self on public.members;
drop policy members_admin_update on public.members;
create policy members_update on public.members for update to authenticated
  using (user_id = (select auth.uid()) or private.is_web_admin(club_id))
  with check (user_id = (select auth.uid()) or private.is_web_admin(club_id));

create index club_settings_updated_by_idx on public.club_settings (updated_by);
create index race_events_created_by_idx on public.race_events (created_by);
