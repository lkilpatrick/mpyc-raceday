# RaceDay handoff · 2026-12-12

**Claude Code · cloud · `claude/project-thread-pdaw3c` (PR #22) · 2026-12-12 14:55 PST · HANDOFF TO CODEX**

Resume here. Codex: merge `origin/claude/project-thread-pdaw3c` into
`integration/raceday` (it already contains integration at `18008bb`), or
continue on this branch. Checks at the handoff commit: `flutter analyze`
clean, 368 app tests, raceday_domain 32 and raceday_backend_supabase 8
package tests, cloudflare `npm test` 13/13. No web/Android/iOS build run
from the cloud container.

### Done (this branch)
- Email: Resend SMTP live on the MPYC Supabase project
  (gcwmbckpxspesswvxmeh). Domain mpyc-raceday.app verified in Resend via
  Cloudflare auto-DNS; Resend's Supabase integration set SMTP (sender
  team@mpyc-raceday.app, "Race Day Admin"). Luke signed in and
  `claim_initial_admin` gave him web_admin (first_admin_email now null).
  Not yet checked: a real signup confirmation and reset email round trip.
- Screens on Supabase (domain repos via lib/core/backend_providers.dart;
  helpers lib/core/race_day_providers.dart, race_day_lookup.dart,
  club_files.dart, current_user.dart, club_settings_store.dart,
  weather_feed.dart): skipper, crew, app_mode hubs + spectator, home,
  race mode (RaceTrackRecorder), incidents, maintenance (+ dashboard),
  checklists, RC duty calendar (DomainCrewAssignmentRepository,
  CrewCalendarCsv), member roster admin (roles via assign_club_roles;
  unlinked roster rows can't hold roles), system settings (club_settings;
  Clubspot/Twilio secrets to Vault via set_club_integration_secret, config
  in club_integrations), audit log, report tab, protest flow, member sync
  log (server_logs kind member_sync), broadcast listener.
- Firestore impls + BACKEND fallbacks removed for courses, check-in,
  timing, RC race, auth, incidents, maintenance, checklists, crew. Routers
  and bootstrap no longer use FirebaseAuth/Firestore; OfflineQueue removed.
- Storage: private buckets `photos` (10 MB images) and `attachments`
  (25 MB), paths `<club_id>/<folder>/...`, stored as `bucket/path`, shown
  via signed URLs (StoredImage). Migration 20261212221509_storage_buckets.
- Weather: Worker /api/weather now ports the whole Cloud Function: MPYC
  Ambient (primary; REST with optional Worker secrets AMBIENT_APP_KEY /
  AMBIENT_API_KEY, else public-dashboard scrape), NWS, CO-OPS, 8 WU PWS,
  plus `primary` (Ambient, else KMRY, KOAR, WU). App polls it every 60 s
  (WeatherFeed; same-origin on web, SITE_URL on native) through
  FeedWeatherRepository, so liveWeatherProvider, station map and
  primaryStationProvider all use it. Weather log entries and alert
  thresholds (club_settings key weather_alerts) on Supabase.
- Domain additions: RaceEventRepository.signOffCrew, watchClubCrewSlots.

### Live site state
- mpyc-raceday.app still serves Codex's older build (Worker 14550faf),
  which reads Firestore, so dashboard cards spin and weather is empty.
  Luke approved deploying this branch (2026-12-12 14:45 PST).
- Deploy attempt on Luke's Mac is BLOCKED: only Homebrew Flutter 3.50.1
  is installed and `flutter pub get` can't resolve (freezed/test vs
  flutter_test pins). Needs Flutter 3.38.5 (CI pin), e.g. a clone of
  flutter/flutter at 3.38.5 in ~/development/flutter-3.38.5. Prepared
  worktree: ~/Developer/personal/mpyc-raceday-deploy-pdaw3c (branch
  deploy-pdaw3c at ac08f7c; pull the handoff commit first). CARTO key is
  in ~/Developer/personal/mpyc-raceday-cf-trial/.env (never print it).
  Razer has a working 3.38.5 toolchain and can deploy instead.
- Deploy: `flutter pub get`; `cd cloudflare && npm ci && npm test`;
  load CARTO_BASEMAPS_API_KEY from .env; `npm run build:web`;
  `npm run deploy` (note the previous Worker version for
  `wrangler rollback`). Verify /api/health, /api/weather (MPYC_AMBIENT
  and `primary` present) and /?web=1. CARTO key must allow
  mpyc-raceday.app (it already allows the workers.dev trial host).

### Next steps, in priority order
1. Deploy this branch (above) and walk every web page signed in as admin.
2. Remaining Firebase: reports_page (Firestore aggregates; plan: load
   rows via Supabase and keep the map-based UI), demo_mode_service +
   demo_gps_service, race_mode/data/gps_track_service.dart,
   models race_track.dart / race_session.dart (Timestamp), then drop
   Firebase.initializeApp from bootstrap and the Firebase packages (keep
   FCM only if push is wired; no FCM code exists in lib yet).
3. Missing server functions: `send-crew-notification` (notifyCrew), push
   sender for weather_alerts/broadcasts, Clubspot member sync writer
   (server_logs member_sync). Target: Worker routes/cron.
4. Clubspot roster seeding per DECISIONS (key by club + clubspot_id,
   approve verified matches before Member, never infer elevated roles).
   Clubspot key now stored via System settings → Vault.
5. Optional Worker secrets AMBIENT_APP_KEY/AMBIENT_API_KEY for reliable
   MPYC station data (scrape may fail).
6. Refactor follow-ups from PR #21 thread: raceColors tokens per rewired
   screen, Notifier controllers, StatefulShellRoute on mobile, RC widget
   tests, per-club branding from club_settings.

### Other open PRs
- #21 `claude/project-thread-rdgny5` @ c0ab40c, ready for review, CI green
  (327 tests, packages, web build). Merge first with a merge commit, then
  retarget #22 to main. Push to main runs firebase-deploy.yml.
- #24 `claude/project-thread-hnvh09` (cloudflare/ only), ready for review.
  Trial Worker https://mpyc-raceday-trial.luke-5a1.workers.dev; CARTO
  rebuild there waits on one wrangler deploy. Open: CI deploy job
  (CLOUDFLARE_API_TOKEN), immutable cache headers for hashed assets.
  This branch's cloudflare/ already supersedes its weather.js.
- #23 iOS setup, #2 admin-takeover fixes: not touched here.

### Needs Luke
- Approve installing Flutter 3.38.5 on the Mac (or deploy from Razer).
- Real signup + reset email test from the new sender.
- Ambient API keys if available; Twilio/Clubspot keys via System settings.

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
