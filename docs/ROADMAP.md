# RaceDay migration roadmap

- [x] Set up a looping public Course 29 demo and 14 restricted test identities.

- [x] Build and locally test Course 29 spectator simulation with 14 devices.
- [ ] Verify real broadcast in staging with RC controls and handset uploads before the first real event.

- [x] Deploy Member approval default and clearer email limit errors.
- [x] Configure custom SMTP (Resend) and verify first admin login.
- [ ] Verify signup confirmation and recovery email round trip.
- [x] Stage Clubspot roster by club and external ID, review duplicate or inactive
      matches and require approval before linking verified accounts.
- [ ] Verify the first real Clubspot preview once club credentials are available.
- [ ] Assess Clubspot as an identity provider separately from portal launch sessions.
- [ ] Design boat registration after roster verification.

This is a proposed sequence. Current open items are in [HANDOFF](HANDOFF.md).

## 1. Establish an integration baseline

- [x] Refresh PR heads and create an isolated integration branch. Preserve
      the original feature branches and the Razer cache changes.
- [x] Bring together #21 and #22 using their ancestry, then #2, #23 and #24.
      Resolve shared Dart and lint conflicts. Review role checks, app IDs,
      native Firebase configuration and dependency lockfiles.
- [x] Run CI checks, Android and web builds on Razer. See [results](HANDOFF.md).
- [ ] Validate iOS simulator, signing and devices on Mac.

## 2. Complete backend migration

- [x] Move every Firestore, Auth, Storage and Functions dependency to
      Supabase or the Worker and remove Firebase except FCM (2026-12-13).
- [ ] Verify migrations, course seed, membership roles, cross-club isolation,
      delayed viewer access and private Realtime channels in staging.
- [ ] Validate check-in, starts, finishes, scoring and race recovery under
      weak connectivity. Move remaining screens, GPS, files and accounts.
- [x] Decide push provider: keep FCM, sent by the club Worker (PR #25).
- [ ] Test Clubspot, login verification, reminders and push delivery end to end.

## 3. Validate Cloudflare and cut over

- [x] Deploy the trial Worker and verify web assets, Supabase Auth connectivity
      and weather. Apply the missing policy migration and run both SQL suites.
- [x] Connect mpyc-raceday.app and add mobile web fallback.
- [ ] Enable and verify each store redirect after publication.
- [x] Switch default login to Supabase, require approval and verify database permissions.
- [ ] Verify confirmation email, recovery and device login end to end. Migrate
      remaining Firestore screens before enabling them for other clubs.

- [ ] Test Worker routes, weather cache, SPA deep links, map keys,
      authentication redirects and web updates in a preview environment.
- [ ] Rehearse data transfer and rollback. Reconcile record counts, identifiers,
      role mappings, tracks and results. Test web, Android and iOS together.
- [x] Obtain owner approval for production changes and retire Firebase
      services other than FCM (2026-12-13).

## 4. Ship mobile

- [ ] iOS device signing and TestFlight; Android release signing and Play.
- [ ] Replace deprecated `FirebaseMessaging.getToken()` (FID migration).
- [x] Load the 2027 MPYC calendar and clear the archived demo races, boats,
      incidents and maintenance from the live club.
- [ ] Review the Role Test grants and app-review access with the owner when testing ends.
