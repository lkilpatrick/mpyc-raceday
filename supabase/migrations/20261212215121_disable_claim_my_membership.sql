-- claim_my_membership (previous migration) would give roster-matched users
-- a no-role membership without admin approval. That conflicts with the
-- verified-signup + club-admin-approval model (club_signup). Keep the
-- function but make it uncallable until that model decides on it.
revoke execute on function public.claim_my_membership(text) from public, anon, authenticated;
