-- ════════════════════════════════════════════════════════════════════
-- Defence in depth on top of RLS: the anonymous role gets nothing (every
-- read in this app requires sign-in), and nobody but the owner can
-- TRUNCATE (RLS doesn't apply to TRUNCATE).
-- ════════════════════════════════════════════════════════════════════
revoke all on all tables in schema public from anon;
revoke all on all sequences in schema public from anon;
revoke truncate, references, trigger on all tables in schema public from authenticated;

revoke execute on function public.my_memberships() from public, anon;
grant execute on function public.my_memberships() to authenticated;

alter default privileges in schema public revoke all on tables from anon;
alter default privileges in schema public revoke all on sequences from anon;
alter default privileges in schema public revoke truncate, references, trigger on tables from authenticated;
