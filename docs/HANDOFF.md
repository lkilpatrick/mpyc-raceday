# RaceDay handoff · 2026-12-12

**Claude Code · cloud · `claude/project-thread-pdaw3c` (PR #22) · 2026-12-12 14:50 PST · WIP, deploying**

- Merged `origin/integration/raceday` at `18008bb`. Working Luke's brief:
  Resend SMTP via Cloudflare DNS, verify signup/reset/first admin,
  Phase 3, Clubspot roster plan, remaining Firebase. Integration should
  merge this branch; don't edit the converted files on integration.
- Converted to Supabase (domain repos via lib/core/backend_providers.dart,
  shared helpers in lib/core/race_day_providers.dart, race_day_lookup.dart,
  club_files.dart, current_user.dart): skipper, crew, app_mode hubs and
  spectator, home, race mode (RaceTrackRecorder), incidents, maintenance,
  checklists, RC duty calendar (DomainCrewAssignmentRepository +
  CrewCalendarCsv), broadcast listener, audit, report tab, protest flow,
  boat checklist history, member sync log (server_logs kind member_sync).
  Firestore impls and BACKEND fallbacks removed for courses, check-in,
  timing, RC race, auth, incidents, maintenance, checklists, crew. Routers
  and bootstrap no longer use FirebaseAuth; OfflineQueue removed.
- Storage: private buckets `photos` (10 MB images) and `attachments`
  (25 MB), paths `<club_id>/<folder>/...`, stored in rows as
  `bucket/path` and shown via signed URLs (StoredImage). Migration
  20261212221509_storage_buckets applied.
- Domain: `RaceEventRepository.signOffCrew` and `watchClubCrewSlots`.
- Still on Firebase: system_settings_page, reports_page,
  demo_mode_service/demo_gps_service, race_mode gps_track_service,
  models race_track.dart/race_session.dart (Timestamp), bootstrap's
  Firebase.initializeApp. No FCM code exists in lib yet.
- Email: Resend SMTP live on the MPYC Supabase project (sender
  team@mpyc-raceday.app, domain verified via Cloudflare auto-DNS, Resend
  Supabase integration). Owner signed in and claimed web_admin.
- Weather: Worker /api/weather now includes MPYC Ambient (primary; REST
  via optional secrets AMBIENT_APP_KEY/AMBIENT_API_KEY, else public
  dashboard scrape), NWS, CO-OPS and WU, plus `primary`. App reads it via
  lib/core/weather_feed.dart (FeedWeatherRepository). Weather log entries
  and alert thresholds (club_settings key weather_alerts) on Supabase.
- Member roster admin page on Supabase (roles via assign_club_roles).
- Luke approved deploying this branch to mpyc-raceday.app (2026-12-12).
- Gaps: `notifyCrew` calls Edge/Worker function `send-crew-notification`,
  which does not exist yet. Resend SMTP not started (needs Luke's
  browser session for Resend/Cloudflare/Supabase consent).
- Checks at this commit: flutter analyze clean, 363 app tests (5 removed
  with OfflineQueue, 13 added), domain 32 and backend 8 package tests
  pass. Builds not run (cloud container).

## Codex to Claude Code | Razer | integration/raceday | 2026-12-12

- Resume from origin/integration/raceday. Claude's separate Phase 3 work
  at 2b1d4ba on origin/claude/project-thread-pdaw3c is still outstanding.
  Preserve it and reconcile handoffs when integrating. Only its two already
  deployed claim migrations were brought over here. Keep self-claim disabled.
- Live MPYC Worker 14550faf-f9a4-4195-985b-38ecbc06de7f supersedes the version
  below. https://mpyc-raceday.app/?web=1 serves the verified release JS.
  Health, weather and mobile routing OK. Supabase migration 20261212221000
  deployed. Six roles confirmed, no memberships yet, self-claim disabled.
  Member preselected on admin approval, no access on signup. Mobile viewer
  only by default. No Clubspot import yet. Read DECISIONS.
- PRIORITY email delivery. Supabase default sender delivered an earlier reset,
  then HTTP 429 over_email_send_rate_limit blocked two resets and a new signup.
  The blocked account was not created. UI now explains this. Custom SMTP
  (Resend suggested) still needs provider selection, verified domain/DNS,
  sender setup and real signup/reset testing. Never commit credentials.
  Verify first admin claim after sign-in. No permission to merge main.
- Checks passed: Flutter analysis, 350 app tests, 45 package tests, 9 Worker
  tests, web release and Android debug builds. Isolated PGlite signup test
  with stub Supabase schemas passed approval, role change and revocation.
  iOS requires Mac. No end-to-end live role assignment or new email sent.

### Previous deployment

**Codex | Razer PC | `integration/raceday` | 2026-12-12 domain deployment**

- [MPYC Worker](https://mpyc-raceday.app) version
  89d0acc1-3051-4909-9494-6ef1814e24f5 deployed. Supabase site and redirect
  URLs updated, trial URLs retained. Chrome desktop and simulated Android
  and iOS confirmed login via /?web=1 on mobile. Both listings unpublished.
  Set IDs independently in cloudflare/wrangler.jsonc when public.
  Nine Worker and 45 package tests passed. No native rebuild for domain change.
  Verified public JS hash and
  Supabase health. Default auth now uses verified signup and role approval.
  One-time owner email configured privately on the MPYC project. No passwords
  transferred. Check first login and recovery with owner.
- Supabase signup tests, 31 RLS and 10 viewer checks passed. Flutter analysis
  clean, 347 tests passed and release web built. Android last built before reset fix. Worker weather
  tests and config validation passed. iOS and a second club deployment untested.
- Reset fix deployed. /?reset=1 and expired callbacks bypass session and
  club loading. Successful code exchange requires a recovery response for
  the active user. Widget tests cover expired, valid and mismatched sessions.
  Live email round trip and successful first admin claim still need checking.
- Next migrate Firestore dashboard queries and legacy Firebase identity reads.
  Legacy data access can fail under Supabase sessions. Additional club builds
  currently expose account management only. See cloudflare/README.md.
- Preserve the original Razer checkout's firebase.json changes. No main merge.

## Resume from either machine

Fetch origin and inspect `origin/integration/raceday` before resuming.
Use the existing Razer worktree at `C:/developer/mpyc-raceday-integration`.
On Mac, preserve unpushed work and create a separate worktree if needed.

```sh
git fetch origin
git worktree add --track -b integration/raceday ../mpyc-raceday-integration origin/integration/raceday
```

Next on Mac, run `flutter pub get` and
`flutter build ios --simulator -t lib/main_mobile.dart` on this branch.
See [project context](PROJECT_CONTEXT.md) for remaining dependencies.
Mac follow-up includes iOS simulator, signing, device and service registration.

## GitHub snapshot · all five PRs open

| PR | Branch | Head | Base | Scope |
| --- | --- | --- | --- | --- |
| [#21](https://github.com/lkilpatrick/mpyc-raceday/pull/21) | `claude/project-thread-rdgny5` | `c0ab40c` | main | Flutter architecture, race engine, UI and mode gating |
| [#22](https://github.com/lkilpatrick/mpyc-raceday/pull/22) | `claude/project-thread-pdaw3c` | `297f98d` | #21 | Supabase schema, repositories, viewer delay, RC timing and race flow |
| [#2](https://github.com/lkilpatrick/mpyc-raceday/pull/2) | `claude/project-thread-p7tbod` | `7b22db3` | main | Roles, web fixes, Android identity and signing |
| [#23](https://github.com/lkilpatrick/mpyc-raceday/pull/23) | `claude/ios-setup-and-fixes` | `4b892a1` | main | iOS build setup and shared simulator fixes |
| [#24](https://github.com/lkilpatrick/mpyc-raceday/pull/24) | `claude/project-thread-hnvh09` | `4086470` | main | Cloudflare web hosting and weather trial |

## Template for the next checkpoint

Replace the current snapshot as work progresses. Keep unresolved items.

- Date and time with zone, agent, machine, working branch, PR and last code SHA
- Goal, completed work, in-progress files and pending decisions
- Checks run, results, skipped checks and machine-specific follow-up
- Blockers, local-only changes and whether the code was pushed
- Exact next action, target branch and any approvals still needed
