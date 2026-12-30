# RaceDay handoff · 2026-12-29

## MPYC 2027 schedule · `codex/mpyc-2027-schedule`

**Codex · Razer PC · 2026-12-29 20:24 PST · from `origin/main` at `14f2873`**

- **Live database complete.** Owner approved the calendar replacement and
  cleanup of demo races, boats, incidents and maintenance. MPYC had only
  two demo events. Exported the affected rows to a verified Windows
  user-encrypted archive outside Git on Razer before changing anything.
  Preserved members, all role grants, review login and boat, courses,
  settings, on-water safety records, weather and audit history.
- The Dec 17 schedule has 97 entries. The July 17–18 FYI regatta covers
  two dates. Verified all 98 listings against the source, including 76
  local times, 22 unspecified times, 13 series and 348 unassigned slots.
  No member assignments or push messages. The clubhouse tab repeats the
  calendar and is not an import source. The March 20 practicum time is TBD.
- Tested the transaction in isolated PGlite with synthetic records and
  the relevant schema, audit and notification triggers. Checked stale
  exports, duplicates, partial input, rollback, reruns and isolation.
  Rechecked every live field, cleanup and retained accounts. No schema
  changes. **Do not reimport** or run the demo seeds against production.
- **20:42 PST · Public replays.** Moved three fictional December races
  into test fixtures. The public archive uses only club publications.
  Kept the standalone Course 29 simulator. Excluded a stale fixture from
  Worker staging. Weather tests and all 46 Worker tests passed, including
  empty, unavailable and published archives.
- **20:46 PST · Calendar imports.** Removed the old export from Flutter.
  The preview and import both expand weekend dates. Repeated rows, invalid
  dates and invalid times block confirmation. An explicit TBD can retract a
  scheduled time. Preserve status, notes and crew on matching events.
  FYI-only listings stay out of race-day selection. Construct local starts
  directly on days when the clocks change.
  The parser matched all 98 live entries. Passed Flutter pub get on 3.38.5,
  534 app tests and 32 domain, 5 UI and 11 Supabase package tests.
- **20:49 PST · Calendar views.** Open the next month with events when
  this month is empty. Filters use the club's series. Added More > Season
  Calendar and an Onshore shortcut. Tested every listing at 320×568 on
  mobile and 1050×525 on web, plus mobile navigation to an event and back.
  Rechecked the unchanged source sheet and all 98 records in production.
- Flutter analyze clean. Passed 534 app tests, the package and Worker
  suites above, 5 Edge Function tests and 8 docs tests. Release web and
  Android debug builds passed. Verified both builds and Worker staging
  exclude the old CSV and replay fixture and retain the PDFs and horn.
  iOS requires a Mac. Mobile navigation needs a future app release.
- **20:58 PST · Web live.** Both checks passed on draft PR #48 at
  `0ab60c4`. Deployed that commit from the development branch for the
  approved MPYC update via [Cloudflare run 52682520955](https://github.com/lkilpatrick/mpyc-raceday/actions/runs/52682520955).
  Verified production health, calendar code, updated guide and replay
  module. The old sample URL serves no JSON. Confirmed January 2027 and
  the Jan 10 2 pm start in the signed-in web calendar in Chrome. Confirmed
  an empty public replay list with the separate demo link still available.
  Verified the encrypted archive and source copy and removed temporary
  plaintext copies on Razer.
- **Main remains at `14f2873`.** Owner approval is still needed to merge
  [PR #48](https://github.com/lkilpatrick/mpyc-raceday/pull/48). An unrelated
  deployment from main before that merge could restore the old web code.
  The live database will retain the 2027 schedule.
  Keep the existing Razer firebase.json edit and the independent
  `codex/raceday-reliability` branch untouched.

---

## Branch checkpoint (`add-google-analytics-site`)

**Claude Code · cloud · `add-google-analytics-site` (from `main` `d85e4b4`) · 2026-12-24 · Google Analytics on the docs site**

- `site/src/layout.html`: gtag.js for G-Z80TDK5XGK in every page head, `allow_google_signals: false`, `allow_ad_personalization_signals: false`.
- `site/src/site.js`: guarded events `open_web_app`, `open_race_display` (mode live/replays/demo), `play_live_demo`, `app_download_click` (store ios/android/web; fires for App Store or Google Play links or `data-store`, none on the site yet), `contact_club_click` (mpyc.org), `guide_section_click`, `guide_read` (reader reached the end of a guide), `generate_lead` on any form submit (no forms yet). Each event also carries `page_section`.
- `site/src/pages/privacy.html`: new "Analytics on this website" section; app statements unchanged.
- No CSP exists for `/docs/` (static assets, no `_headers`, Worker sets none), so nothing to update.
- Checks: docs site tests (`8/8`, two new), Worker `npm test` (`43/43`). Not run: Flutter checks (no Dart changes). Draft PR, not merged; needs owner approval. To see events, register the custom parameters in GA if wanted.

---

## Branch checkpoint (`claude/offline-finishes-tracks`)

**Claude Code · cloud · `claude/offline-finishes-tracks` (from `main` `b44085b`) · 2026-12-16 · Offline finishes, offline boat tracks, real members in crew Auto-assign**

- Finishes: `lib/core/offline/offline_store.dart` and `lib/features/timing/application/finish_outbox.dart` add a SharedPreferences outbox. `FinishRecorder` gives each finish a client UUID and queues it when a save times out (10 s) or fails without a server refusal; `recordFinish` now upserts with that id, so a resend cannot duplicate. Undo works on queued finishes. The scoring step marks them "saved on this phone"; FINALIZE flushes first and refuses while any are waiting.
- Tracks: `lib/features/race_mode/application/pending_tracks.dart` saves unsent points (debounced, every 3 s) and the summary. `RaceTrackRecorder` restores leftovers on start and `finish` returns false when the upload has to wait. `lib/shared/widgets/offline_sync.dart` (mobile only) resends finishes and tracks on launch, reconnect, resume and every 30 s.
- Crew: `crewCandidates` and `fairCrewSlots` replace the hardcoded demo-name dropdown and the Auto-assign stub on the web event panel and bulk Reassign Crew. Slots now store real roster member ids, one person per event, fewest duties first.
- Docs: On the water, Race committee, FAQ, Club admin and the features page updated; the paper finish sheet is now an optional backup.
- Checks: `flutter analyze` (`No issues found!`), `flutter test` (`522 passed`), `raceday_domain` (`32/32`), `raceday_ui` (`5/5`), `raceday_backend_supabase` (`10/10`), `flutter build web --release -t lib/main_web.dart` (built), docs site tests (`6/6`). Not run: Worker `npm test` and Edge Function tests (untouched), device builds. Not merged; needs owner approval.

---

## Branch checkpoint (`feat/editable-weather-stations`)

**Antigravity · Razer PC · `feat/editable-weather-stations` (from `main` `d6193dd`) · 2026-12-13 · Editable multi-station weather CRUD on Weather page & System Settings**

- `cloudflare/src/weather.js` & `cloudflare/test/weather.test.js`: `resolveStationConfig` now reads a full `stations: [...]` array from `club_settings.weather` (supporting multiple AmbientWeather, NOAA NWS, NOAA CO-OPS, and Weather Underground stations with coordinates, distance, primary flag, and dashboard IDs).
- `lib/features/weather/presentation/widgets/weather_stations_editor.dart`: added reusable `WeatherStationConfig` + `WeatherStationsEditor` widget for adding, editing, setting primary, deleting, and loading MPYC defaults (12 stations), persisting to `club_settings.weather.stations` and writing `AuditService` logs.
- `lib/features/weather/presentation/web/weather_log_page.dart`: added a **Manage Stations** button (gated to `web_admin`) on the Current Weather page that opens `WeatherStationsEditor` and refreshes live station feeds on save.
- `lib/features/admin/presentation/web/system_settings_page.dart`: embedded `WeatherStationsEditor` in the Weather settings tab while preserving `stations` when saving alert thresholds.
- `supabase/seed/mpyc_club_settings.sql`: updated MPYC seed with all 12 stations in `club_settings.weather.stations`.
- Checks: `flutter analyze` (`No issues found!`), `flutter test` (`490/490 passed`, including new `test/widget/weather_stations_editor_test.dart`), Worker `npm test` (`30/30 passed`). Not merged to `main` yet (awaiting owner approval to merge & deploy).

---

## Branch checkpoint (`feat/club-configurable-settings`)

**Antigravity · Razer PC · `feat/club-configurable-settings` (includes `fix/web-course-marks-first-click`) · 2026-12-13 12:06 PST · Unhardcode weather stations, map center, club branding, and de-brand docs**

- **Weather stations (`cloudflare/src/weather.js`, `cloudflare/src/index.js`, `lib/features/admin/presentation/web/system_settings_page.dart`):**
  - Added `resolveStationConfig(env, clubWeatherSettings)` reading station IDs from Supabase `club_settings` (`weather`) or Worker `WEATHER_STATIONS_JSON` (falling back to MPYC stations only when `CLUB_SLUG` is unset or `mpyc`), and generalized `pickPrimary` / `normalizeAmbient`.
  - Added Weather Stations settings UI (`ambientDashboardId`, `ambientStationName`, `nwsStations`, `coopsStationId`, `wuStations`) in Admin → System Settings → Weather.
- **Map center & Club Identity (`lib/core/club_branding_provider.dart`, `system_settings_page.dart`, `course_map_widget.dart`, `rc_home_screen.dart`, `spectator_screen.dart`, `rc_running_step.dart`, `race_replay_viewer.dart`, `weather_log_page.dart`):**
  - Added `clubMapConfigProvider` (reads `club_settings.race` `mapCenterLat`/`mapCenterLon`/`mapDefaultZoom`) and `ClubMapConfig.centroid(...)` so maps auto-center on club marks or club settings rather than hardcoded Monterey Bay coordinates.
  - Layered `clubBrandingProvider` over `club_settings.branding` + `clubs` + `AppConfig` and added Club Identity + Race Area Map Defaults fields in Admin → System Settings → Race.
- **UI copy & mobile entry (`cloudflare/src/entry.js`, `cloudflare/club-build.js`, `course_sheet_page.dart`, `login_screen.dart`, `web_login_page.dart`, `no_access_page.dart`, `admin_dashboard_page.dart`, `season_calendar_page.dart`, `weather_log_page.dart`, `live_weather.dart`, `noaa_weather_service.dart`, `racing_rules_reference_screen.dart`):** replaced hardcoded MPYC/Monterey UI copy with `clubBrandingProvider` / Worker `CLUB_NAME` & `CLUB_SHORT_NAME`.
- **Docs & onboarding (`site/`, `README.md`, `docs/NEW_CLUB_ONBOARDING.md`):** de-branded docs site and README to RaceDay and added the new-club onboarding runbook.
- **Checks:** `flutter analyze` (`No issues found!`), `flutter test` (`486/486 passed`), `flutter build web --release -t lib/main_web.dart` (`Built build\web`), Cloudflare Worker `npm test` (`29/29 passed`), Docs site `npm test` (`5/5 passed`). Not merged to `main` yet (awaiting owner approval to merge & deploy).

---

## Branch checkpoint (`fix/web-course-marks-first-click`)

**Antigravity · Razer PC · `fix/web-course-marks-first-click` (from `origin/main` `e3dd4d4`) · 2026-12-13 11:54 PST · Web course first-click marks, calendar CSV import, audit log, and RBAC CRUD fixes**

- `lib/features/courses/presentation/web/course_sheet_page.dart` + `test/widget/course_sheet_page_test.dart`: preloaded `marksProvider` and `markDistancesProvider` in `CourseSheetPage.build` and switched `_CourseDetailDialog` to reactive `ref.watch(...)` so Race Area Map marks and course legs render on the first click.
- `lib/features/crew_assignment/data/crew_calendar_csv.dart` & `lib/features/crew_assignment/presentation/web/calendar_import_dialog.dart`: added RFC-4180 CSV parsing (`CrewCalendarCsv.parseCsvText`) that skips leading revision banners and preserves quoted commas, fixed `DropdownButtonFormField` crashes & layout overflow (`isExpanded: true`, nullable `"— Skip —"` mapping, auto-matched MPYC columns), switched validation to `CrewCalendarCsv.parseRow`/`parseDate`, guarded UTF-8 CSV decoding (CSV-only), and logged `import_calendar` to `AuditService`.
- `lib/shared/services/audit_service.dart`, `lib/features/admin/presentation/web/system_settings_page.dart`, `lib/features/admin/presentation/web/member_management_page.dart`: added repository/club DI to `AuditService`, added error display + `500` entry count fix to `AuditLogTab`, added audit logging for settings saves and member create/update/delete, and wrapped member create/edit/bulk-delete in `try/catch` error toasts.
- `test/widget/calendar_import_and_audit_test.dart` & `test/unit/admin/member_roster_crud_test.dart`: added 8 unit/widget tests covering the real 2026 MPYC calendar CSV, 4-step `CalendarImportDialog` flow, `AuditService` + `AuditLogTab`, and `MemberRosterActions` RBAC/CRUD (`assign_club_roles` RPC + unlinked guard).
- Checks: `flutter analyze` (`No issues found!`), `flutter test` (`486/486 passed`), `flutter build web --release -t lib/main_web.dart` (`Built build\web`), `raceday_backend_supabase` (`10/10`), `raceday_domain` (`32/32`), Edge Function tests (`5/5`), Cloudflare Worker tests (`27/27`). Not merged to `main` yet (awaiting owner approval to merge & deploy).

---

## Current state (read this first)

**Claude · Mac · `main` · 2026-12-14 03:45 UTC · Both apps submitted to the stores; all PRs merged and deployed; branches and worktrees cleaned up**

Entries below this section are a history log. Where an older entry disagrees
with this section, this section wins.

### What is live
- `main` has all ready PRs and branches merged: PR #29 (`claude/ios-device-signing`),
  PR #30 (`claude/race-abandon-fixes`), PR #31 (`claude/user-docs`), PR #32
  (`claude/signin-docs-button`), PR #33 (`claude/signal-number-coming-soon`),
  PR #34 (`claude/desktop-screenshots`), `codex/mobile-cancel-qa`,
  `codex/web-demo-review`, `codex/docs-feature-qa`, plus this Mac mobile QA pass.
  CI (`Flutter CI`, `Backend tests`, `Deploy to Cloudflare`) is green and live at
  https://mpyc-raceday.app and https://mpyc-raceday.app/docs/.
- `claude/docs-header-hover` (PR #35, Claude cloud): keeps the docs header Open the app
  button teal on hover and makes links in dark docs sections teal. Luke approved putting it live.
- `claude/docs-deep-guides` (Claude cloud): deepens the user guides. CLUB_ADMIN is now an
  end-to-end setup walkthrough (settings, fleets, boats, members and Club access, courses,
  calendar CSV import, crew, checklists); new ON_THE_WATER (weak-signal behaviour taken from
  the code, printable RC checklist), FAQ and GLOSSARY; troubleshooting in every guide;
  screenshots inside guides (`site/src/img/admin/`, Members emails and phones hidden).
  `site/build.mjs` renders `![alt](../../site/src/img/...)` images and `- [ ]` checklists,
  with print CSS. Found in the code, not fixed: finishes have no offline queue, track points
  are memory-only until uploaded, and web Auto-assign stores a made-up member id per slot.
  Luke approved putting it live.
- **Every push to `main` deploys production.** `.github/workflows/cloudflare-deploy.yml`
  builds web and runs `wrangler deploy` to Worker `mpyc-raceday-trial`, which serves
  https://mpyc-raceday.app. It overwrites any manual or branch deploy. The GitHub
  secrets it needs (`CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`,
  `CARTO_BASEMAPS_API_KEY`) are set.
- Backend: one Supabase project per club (MPYC: `gcwmbckpxspesswvxmeh`) for Auth,
  Postgres with RLS, Realtime and Storage; one Cloudflare Worker per club for web
  assets, `/api/weather`, `/api/race`, `/api/health`, `/api/push/dispatch` and a
  one-minute cron. Supabase Edge Function `clubspot-roster` handles roster staging.
- Firebase: only Firebase Cloud Messaging remains, for push on iOS and Android (verified on real devices)
  (`firebase_core` + `firebase_messaging`, `lib/core/push/`, Worker `src/push.js`).
  No Firestore, Firebase Auth, Functions, Hosting or Storage. MPYC builds default
  to Firebase project `mpyc-raceday` (sender `856196031997`); the client values in
  `lib/core/push/push_config.dart` are public Firebase app config, not secrets.
- Push migration `20261213033740_push_notifications` is applied to live Supabase.
  Worker secrets `FCM_SERVICE_ACCOUNT_JSON`, `SUPABASE_SERVICE_ROLE_KEY` and
  `PUSH_DISPATCH_SECRET` are set.
- `/watch/` public display uses the real CARTO basemap; the key is stamped in at
  build time by `cloudflare/build-web.js` and is on `main`.
- Since the first review (2026-12-13 morning): active-race background GPS on Android
  and iOS, mobile QA fixes (PR #28), public replay archive at `/watch/?replays=1`,
  December demo fixtures in a separate local Supabase stack ([DECEMBER_DEMO](DECEMBER_DEMO.md)),
  iPhone signing guide ([IOS_DEVICE_TESTING](IOS_DEVICE_TESTING.md)).
- Toolchain: Flutter 3.38.5 (CI pin). On the Mac use `mise exec flutter@3.38.5 --`;
  Homebrew Flutter 3.50.1 cannot resolve the locked dependencies.

### Devices and testing (2026-12-13)
- PR #28 (mobile QA fixes) is merged and deployed to production.
- Luke's iPhone is signed, registered and running a release build; push verified on
  the real iPhone and on Android. Reinstall: plug in the phone and run
  `flutter run --release -d 00008160-0010552018834036 -t lib/main_mobile.dart --dart-define-from-file=.env`.
  Signing steps: [IOS_DEVICE_TESTING](IOS_DEVICE_TESTING.md). If an install fails with a
  code signature error on `Flutter.framework`, delete `build/ios` and rebuild (a stale
  unsigned build cache, documented in PR #29).
- Android release APK (smoke-tested) is on the Mac in
  `~/Developer/personal/mpyc-raceday-builds/`.
- Mac Android emulator: AVD `RaceDay_Pixel_API36` (Play image, FCM works).

### Store submission readiness (PR from `claude/store-submission-readiness`, 2026-12-13)
- Merges Antigravity's `feat/store-submission-readiness` with `main`: self-service
  account deletion (`POST /api/account/delete` in the Worker, Delete Account in
  Profile and on the pending-approval gate), `/docs/privacy.html` (`#delete-account`)
  and `/docs/support.html`, iOS `PrivacyInfo.xcprivacy` +
  `ITSAppUsesNonExemptEncryption=false`, Android `allowBackup=false`, Member Portal
  hidden until Clubspot is enabled with a portal URL.
- Delete Account uses one shared dialog (`lib/features/auth/presentation/delete_account_dialog.dart`):
  red warning that deletion is permanent and that a club admin must recreate the
  account and roles, and the button stays disabled until the user types DELETE.
- Endpoint review: token verified server side via `/auth/v1/user`, only that user
  id is deleted (body ignored), service role key stays in the Worker secret.
- Bug found and fixed: deleting a login linked to a `members` roster row failed,
  because the FK's `on delete set null` ran through `members_guard_self_update`
  with no JWT. Migration `20261213215829_account_deletion_unlink.sql` lets that
  unlink through only when the login no longer exists; test
  `supabase/tests/account_deletion_test.sql`. Applied to live 2026-12-13 21:58 UTC
  (Luke-approved); the SQL test passed 5/5 on live inside a rolled-back transaction
  with throwaway users (no leftovers). PR #36 is merged and deployed.

### Store submission (2026-12-14)
- **iOS:** 1.0.0 (build 1) from `main` `277a9c7` uploaded via `xcodebuild -exportArchive`
  (destination upload, Xcode cloud signing) and **submitted for App Review**
  2026-12-14 ~03:20 UTC. App Store Connect app id 6846843014, US + Canada, free,
  4+ rating, universal (iPhone and iPad screenshots uploaded).
- **Android:** release 1.0 (versionCode 1) live on Internal testing (tester list
  "MPYC testers") and **sent to Google for Production review** 2026-12-14 03:36 UTC,
  US + Canada. Play app id 4972861208077927520 in org account Pitter Patter Diving LLC.
  Managed publishing is off, so it goes live as soon as Google approves.
- Listing text, privacy and Data safety answers, ratings and review notes:
  [STORE_LISTING](STORE_LISTING.md). Crew chat is hidden in 1.0 (no Report/Block).
- **Reviewer account** `appreview@mpyc-raceday.app` (live Supabase, roles member,
  crew, skipper, rc_chair; boat "Review Boat" 0000). Password only in Luke's Keychain
  item "MPYC RaceDay App Review demo account" and in both consoles. It is checked in
  on Demo Race Day; keep it until both reviews finish.
- **Demo Race Day** (`14b236ef…`, `is_demo`): `session_status` was set to `running`
  for ~2 minutes to record Play's foreground-location video, then reset to
  `start_pending`. Video: Luke's Google Drive "MPYC Race Day - foreground location
  demo.mp4" (anyone with link can view), copy in
  `~/Developer/personal/mpyc-raceday-builds/store-assets/`.
- **Signing and builds (Mac only, never in git):** Android upload keystore
  `~/Developer/personal/mpyc-raceday-signing/` (`upload-keystore.jks` +
  `key.properties`, password in Keychain item "MPYC RaceDay Android upload
  keystore"; Luke to back it up). Point `android/key.properties` at it (symlink).
  Release artifacts and screenshots: `~/Developer/personal/mpyc-raceday-builds/`.
- **Next store build:** bump `version:` in `pubspec.yaml` (build number must
  increase), `flutter clean`, then `flutter build ipa` / `flutter build appbundle`
  with `-t lib/main_mobile.dart --dart-define-from-file=.env`. `flutter clean` matters:
  a leftover simulator build puts a simulator `objective_c.framework` in the archive
  and App Store upload fails. PR #43 added `MinimumOSVersion` to
  `ios/Flutter/AppFrameworkInfo.plist` for the same validation.

### Open items (owner = who must act)
The prioritized list for the first real race is [GO_LIVE](GO_LIVE.md) (2026-12-13).

1. **Store review** (Luke): watch for Apple and Google review emails and answer any
   questions; declare trader status in both consoles (Play requires it by
   February 2027). After approval, remove or keep the reviewer account.
2. **Clubspot** (Luke): supply the live API key and club ID in System Settings, then
   run the first real roster preview ([CLUBSPOT](CLUBSPOT.md)).
3. **Weather** (Luke): Worker lacks `AMBIENT_APP_KEY` / `AMBIENT_API_KEY`, so the MPYC
   station falls back to KMRY.
4. **Test data cleanup** (Luke approves, agent runs): delete the `Demo Race Day`
   event and its demo boats' tracks, and revoke the six Role Test accounts' live
   grants (one is an extra Web Admin). The 14 simulator accounts have zero grants.
5. **Email round trip** (agent + Luke): verify signup confirmation and password reset.
6. **On-water test** (Luke): horn detection and background GPS on the real iPhone.
7. **`getToken` deprecation** (agent): `lib/core/push/push_service.dart` still calls
   `FirebaseMessaging.getToken()`, deprecated in firebase_messaging 17 (FID migration).
   Optional: Vault secrets `push_dispatch_url` / `push_dispatch_secret` for instant
   push instead of the one-minute cron ([PUSH_SETUP](PUSH_SETUP.md)).
8. **Real race broadcast** (agent): verify `/api/race` with RC controls and handset
   uploads before the first real event.
9. **Refactor follow-ups** (agent): colour tokens per feature, Notifier controllers,
   mobile `StatefulShellRoute`, RC widget tests, per-club branding from `club_settings`.
10. **Other clubs** (agent, when Luke asks): non-MPYC builds stop at the accounts
    and approvals page; `club_access.dart` only opens the full app for `mpyc`.
11. **QA follow-ups** from PR #28: `connectivity_plus` offline after hot restart in the
    simulator; "Race 1 of 3" counts postponed starts. (Apple Maps red pins fixed and
    merged to `main`.)

### Branches and PRs (2026-12-14)
- Zero open PRs. PRs #36 to #43 are merged and deployed. Merged remote branches and
  the Mac worktrees `mpyc-raceday-golive` and `mpyc-raceday-store-release` are
  removed; the Mac checkout is on a clean `main`.
- `origin/integration/raceday` is left: one unmerged commit (`32a3970`, a stale
  HANDOFF note from 2026-12-13). Delete it when nobody needs it.
- `main` is the active primary branch. New work should use a fresh branch and a
  PR into `main`.

### Checks for this checkpoint
- Flutter 3.38.5 (`mise`): `flutter pub get`, `flutter analyze` clean, `flutter test`
  (477/477), package tests (`raceday_domain` 32/32, `raceday_ui` 5/5,
  `raceday_backend_supabase` 10/10), release web build (`lib/main_web.dart`),
  Android debug APK (`lib/main_mobile.dart`).
- Mobile integration suite (`integration_test/race_day_flow_test.dart`): 15/15 on
  Android API 36 emulator (`emulator-5554`, `RaceDay_Pixel_API36`) and 15/15 on
  iOS 27.2 simulator (`iPhone 18 Pro Max`), preserving the signed-in session on
  `iPhone 18 Pro`.
- Backend & docs: Worker `npm test` (27/27), Edge Functions (5/5), docs site
  `site/test/build.test.mjs` (5/5).
- Live production verified: `https://mpyc-raceday.app/api/health`,
  `/api/weather`, and `/docs/` after Cloudflare auto-deploy.
- Skipped: physical on-water GPS/horn/two-device tests (remain marked `Field` in
  [FEATURE_QA](FEATURE_QA.md)); live Supabase mutations avoided.

---

## History

**Claude · Mac · `claude/mobile-small-fixes` · 2026-12-14 · Mobile QA follow-ups**

- Timing dashboard "Race N of M" counts distinct race numbers (`raceCountFor`); recalled/postponed restarts no longer add races.
- Offline banner re-checks every 10 s while offline and on resume, and a late first check can't override a newer event (stale "offline" after hot restart).
- Relaunch with a stored session opened Onshore: the saved mode was only read on the sign-in screens. `MobileShell` now loads it once per run, and `allowedAppModesProvider` returns null (keep saved mode) while roles, duty and today's races load on Supabase too.
- Not changed: `getToken` (FID move needs the Worker and a device test). GO_LIVE item 2 corrected: Resend SMTP is live; only the round-trip test is left.

**Claude · Mac · `claude/golive-prep` · 2026-12-13 · Go-live checklist, maintenance templates, audit triggers, weather history, demo protests**

- [GO_LIVE](GO_LIVE.md): prioritized checklist for the first real race (owners, where to act).
- Audit: production `audit_logs` was empty (only a few web screens logged, best effort). Migration `20261213233000_audit_triggers_demo_flags` adds `private.audit_row_change()` row triggers on 30 tables (race events/starts, finishes, check-ins, protests, maintenance, boats, courses, members, roles, settings, crew, manual weather). Source `db`; PII/secret columns logged as `{changed: true}` only; touch-only updates skipped; automated weather skipped. Adds `is_demo` to incidents, maintenance_requests, scheduled_maintenance. Audit tab gained Race Control/Timing/Fleet/Members/Weather filters and readable change summaries. **Not yet applied to live** (needs Luke's OK).
- Maintenance: 17 templates (`maintenance_templates.dart`) and an **Add from Templates** picker on the schedule page. Fixed new scheduled items failing to save (client sent a non-uuid id).
- Weather: Worker cron `recordWeather` (`cloudflare/src/weather_log.js`) upserts `weather_current` for every station and appends the primary reading to `weather_entries` (source `station`) every 10 min, every 5 during a non-demo race (linked to it). Needs the migration-free tables only; works once deployed.
- Demo data: `supabase/seed/golive_demo_ops.sql` (4 protests/redress/complaint, 3 maintenance requests, all `is_demo`, text starts `[DEMO]`), cleared by `clear_demo_ops.sql`. Not loaded to live yet.
- Checks: `flutter analyze` clean, `flutter test` 496/496, Worker 42/42, SQL tests on a plain `supabase/postgres:17.4.1.054` container with `supabase/tests/plain_postgres_stubs.sql`: audit 11/11, rls 31/31, account deletion 5/5, push 21/21, abandonment 17/17, viewer 10/10, signup pass. Seed and clear scripts run twice idempotently there.

**Antigravity · Mac · `feat/store-submission-readiness` · 2026-12-13 · App Store & Google Play compliance (account deletion, privacy/support docs, iOS privacy manifest)**

- Added `POST /api/account/delete` in `cloudflare/src/account.js` (+ 4 unit tests in `cloudflare/test/account.test.js`) verifying the caller's Supabase bearer token before calling Supabase Auth Admin delete with `SUPABASE_SERVICE_ROLE_KEY`.
- Added `AuthRepository.deleteAccount()` + in-app **Delete Account** confirmation flow in `ProfileScreen` (requiring `DELETE`) and on the pending-approval gate in `ClubAccess`.
- Hid **Open Member Portal** in `ProfileScreen` unless Clubspot is enabled with a real `https://` `portalUrl` in `club_settings`, and added **Privacy Policy** and **Help & Support** links on `ProfileScreen` and the sign-in screen.
- Added `site/src/pages/privacy.html` (with `#delete-account` anchor) and `site/src/pages/support.html` to the Cloudflare docs site (`/docs/privacy.html` and `/docs/support.html`) and footer.
- Added `ITSAppUsesNonExemptEncryption = false` to `ios/Runner/Info.plist`, created & registered `ios/Runner/PrivacyInfo.xcprivacy` in Xcode Resources, and set `android:allowBackup="false"` in `AndroidManifest.xml`.
- Verified: `flutter analyze` clean, `flutter test` 481/481 (including `profile_store_compliance_test.dart`), Worker 31/31, Functions 5/5, docs site 5/5, `plutil -lint` + `xcodebuild -list` clean, release web build, Android debug APK.

**Antigravity · Mac · `fix/ios-map-drawn-markers` · 2026-12-13 · Custom drawn boats and course marks on iOS Apple Maps & Android Google Maps**

- Replaced generic red Apple Maps pins (and default Google Maps teardrop pins) in `lib/shared/widgets/race_map_view.dart` with Retina canvas-rendered PNG bitmaps (`lib/shared/widgets/race_map_markers.dart`): directional sailboat hulls rotated to heading (15° buckets with sail-number badges, distinct RC signal boat hull, greyed stale state) and circular course buoys with centered mark codes and selected highlight rings.
- Forwarded boat `heading` in `rc_live_providers.dart` (and inferred replay heading from consecutive track points when absent) and updated all five map callers (`rc_home_screen.dart`, `rc_running_step.dart`, `spectator_screen.dart`, `race_replay_viewer.dart`, `course_map_widget.dart`).
- Handled `apple_maps_flutter` 1.4.0's annotation-view caching by awaiting custom bitmap bytes before adding annotations and keying `AnnotationId` with the visual spec key so steady-heading movement animates smoothly while turns/stale/selection changes cleanly swap images.
- Verified: `flutter analyze` clean, `flutter test` 480/480 (including `test/widget/race_map_markers_test.dart`), `integration_test/race_map_markers_test.dart` passed and visually verified on iOS 27.2 Simulator (`iPhone 18 Pro Max`), `iPhone 18 Pro` updated in place, Android debug APK + 15/15 Android emulator integration tests passed, release web build, Worker 27/27, Functions 5/5, docs 5/5.

**Antigravity · Mac · `main` · 2026-12-13 · Codex handoff merge, mobile QA fixes & simulator pass, repo cleanup**

- Reviewed, verified, committed (`31c1e59`), and pushed Codex's `codex/docs-feature-qa` branch, then merged PR #29 (`claude/ios-device-signing`), `codex/mobile-cancel-qa`, and `codex/docs-feature-qa` into `main` (`7badfa5`; PR #34 was already merged). Verified `Flutter CI`, `Backend tests`, and `Deploy to Cloudflare` green on `main`.
- Mobile QA bug fixes found while inspecting & exercising `Field` items from [FEATURE_QA](FEATURE_QA.md):
  - Fixed RRS 26 timing in `RacingRulesReferenceScreen` (`5-4-1-0`, previously said `4 min / 3 min`) and added direct **Search Rulebook** (`/rules`) and **Situation Advisor** (`/rules/advisor`) buttons on the Skipper/Crew Rules quick-reference tab.
  - Fixed a mobile navigation trap in `SituationAdvisorScreen`, `DefinitionsScreen`, and `RuleDetailScreen` where `context.go('/rules/detail/...')` replaced the entire stack and removed the back button; switched to `context.push(...)`.
  - Fixed async name prefill in `SkipperProfileScreen` and `CrewProfileScreen` so cold-opened profile screens populate the member's display name once `currentUserProvider` resolves without overwriting user edits.
- Added `test/widget/mobile_feature_qa_test.dart` (5 tests covering RC Race History, Scoring auto-advance to Review, Review summary + DNF & Finalize + Clubspot Ready, Skipper/Crew profile persistence + Crew Home badge, and Rules quick ref + Search + 4-step Situation Advisor back navigation) and wired it into `integration_test/race_day_flow_test.dart` (15 tests total).
- Verified 15/15 on Android API 36 emulator (`RaceDay_Pixel_API36`) and 15/15 on disposable iOS 27.2 simulator (`iPhone 18 Pro Max`), plus visual check of signed-in `iPhone 18 Pro`. Updated [FEATURE_QA](FEATURE_QA.md) honestly (leaving true physical/multi-device items marked `Field`).
- Pruned merged remote branches and clean local Mac worktrees.

**Codex · Mac · `codex/docs-feature-qa` · 2026-12-13 · 108-feature QA matrix, Crew Home & CSV fixes, responsive docs CSS**

- Built [docs/FEATURE_QA.md](FEATURE_QA.md) auditing all 108 shipped features across automated tests, web/mobile checks, and field-only items.
- Fixed Crew Home (`crew_home_screen.dart`) to show active boat/position info and water Check In / Check Out controls, fixed Crew Availability CSV export across past and upcoming assignments (`crew_assignment_formatters.dart`), updated user guides and `site/src/style.css` responsiveness, and added widget/unit tests (`crew_home_test.dart`, `rotation_report_test.dart`, `site/test/build.test.mjs`).
- Reviewed, verified (469/469 Flutter tests, Worker 27/27, Functions 5/5, site 5/5), committed (`31c1e59`), and merged to `main` by Antigravity on Mac.

**Codex · Mac · `codex/mobile-cancel-qa` · 2026-12-13 · iOS and Android regression pass**

- Replaced a commented-out integration test with real Flutter controls using fake repositories, time and signals. Fixed a 25 px timer overflow on the short test viewport and made the reset dialog scrollable. Centered the test trigger after the iOS status bar intercepted a tap.
- Run `flutter test integration_test/race_day_flow_test.dart -d <virtual-device-id>` with Flutter 3.38.5. Use disposable devices or temporary app ID suffixes to preserve existing sessions. This run used `.mobileqa` for both. No live data writes, physical device installs or deployments.
- 10/10 passed on iPhone 18 Pro (iOS 27.2 simulator, build started before sync) and 10/10 on Android API 36 (emulator, rerun after sync).
- Coverage includes abandon before and after the gun, simulated remote abandon, recall and postpone followed by restart, and keeping vs resetting a race with check-in removal. Live delivery and hardware signals require separate verification.
- Analyze clean, 464 Flutter tests passed. Domain/UI/Supabase package tests 32/5/10, Worker 27 and Functions 5 passed. Web release, Android debug and iOS simulator app builds passed before syncing f193610. Rechecked analysis and Flutter tests after sync.

**Codex · Mac · `codex/web-demo-review` · 2026-12-13 · Web demo QA based on 36d7437**

- Isolated Supabase project `rdwebdemo`, web preview at http://127.0.0.1:8175/ on this Mac. The temporary stack, local-only account and defines are outside Git. Use the runbook to recreate it. No production data changes, external sync or deployment.
- Seed now ties skippers, crew, race counts, check-ins, schedules, repairs, checklists, rule references and broadcasts to the December events. Repeated local SQL loads passed `supabase/seed/verify_december_demo.sql`. Older demo member IDs keep their identity fields, so the four original local accounts were backfilled via the local admin. Start with a fresh stack for complete identities.
- Verified all 26 static admin routes in Chrome, all seven report tabs, sample roster preview, sign-in, replay and delayed viewer. Cold links to Reports and Race Events now survive authentication startup. Verified the drawer on a 390 px viewport. Wide tables scroll horizontally. Removed the inactive notification icon. Public Course 29 restart and all three replays passed at 390 and 1440 px, including stepping and scrubbing.
- The local profile uses explicit demo weather. The real Windy iframe returned 403 during the initial local test. Live station delivery, real Clubspot sync and outbound mail were outside this demo pass. Leave the live viewer idle until an actual broadcast.
- Flutter 3.38.5 pub get, analyze, 463 tests, domain/UI/backend packages (32/5/10), web profile and release builds, Worker (27), Functions (5), docs build and tests (4) passed. Mobile builds skipped for this web pass.

**Claude · Mac · `claude/race-abandon-fixes` (PR #30 → `main`) · 2026-12-13 10:15 PST · Race cancel/postpone/abandon, Cancel & reset, check-in contrast**

### Done
- Picked up the December demo work (main already merged it; this branch took main's GPS conflict resolution).
- `RaceControl` (`lib/features/rc_race/application/race_control.dart`) owns start, general recall, postponement, abandon, undo abandon, reset and Cancel & reset. The start sequence controller queues these after its race start writes (ordering matters: a late start must never reopen an abandoned race).
- Abandon (sequence screen or RC flow): session abandoned, `race_starts.is_abandoned`, demo fleet stopped, fleet broadcast (push unless demo). Recall/postpone after the gun clears `started_at` (`clearStart`). Sequences halt when the race is abandoned, finalized or reset elsewhere. FinishRecorder refuses void starts.
- Cancel & reset: RC flow banner menu, Review step, web event panel. Abandons a race in progress, then `reset_race_event` RPC wipes the run. Demo races reseed sample check-ins.
- Check-in screen: app bar text/tabs/Close used dark or navy on navy; tile overlap; DEMO-22 badge.

### Checks (Mac · Flutter 3.38.5)
- `flutter analyze` clean; `flutter test` 460 pass; packages domain, ui, backend_supabase pass (fixed merged replay test that compared a UTC DateTime with a local one).
- `supabase/tests/race_abandonment_test.sql`: 17/17 on a throwaway `supabase/postgres:17.4.1.054` container with all migrations (needs stubs: realtime.messages/topic(), auth.users email_confirmed_at/deleted_at, storage columns, auth.uid() reading request.jwt.claims). rls/active_membership/clubspot SQL tests fail there on vault/auth-stub gaps unrelated to this change.

### Next steps
1. Done 2026-12-13 09:57 PST: `20261213175753_race_abandonment` applied to production (Luke approved).
2. Simulator pass done on the iPhone 18 Pro sim against live Supabase (Demo Race Day): abandon from Racing, Cancel & reset (demo reseeded to 6 boats), gun → general recall (start cleared, demo fleet stopped), postpone → abandon from idle (banner, no restart), undo abandon before the gun → Start Pending. Android emulator (signed in until another session reinstalled the app): received the abandon broadcast and showed Abandoned; found the stale check-in list (12 for 6) and the live-position broadcast crash, both fixed.
3. Another session was driving the same simulator and emulator at 10:05 (it reinstalled the Android app, signed out, and launched a DEBUG build on the iPhone sim). Coordinate device use.

## Codex | Razer PC | Public season replay archive

The public archive at /watch/?replays=1 contains the three completed
December fixtures as static assets. It also reads opt-in snapshots
from the active club's Supabase project. RC chairs and web admins
publish or remove replays in finalized event details. Anonymous
visitors can browse by season, play or step 20 seconds. The live feed
retains the five-minute delay. No live race or other demo rows were
added by the static asset export.
Local PostgreSQL checked unpublished and reopened race denial,
anonymized snapshots, access control and removal. Chrome checked all
three guest demos on desktop and phone viewports. The initial looping
demo still opens without a session.

## Codex | Razer PC | Main release, December 13

Reconciled the December demo and replay work with main at 9e106e0.
The active-race GPS streams keep background settings and use Android's
platform GPS provider with the existing fallback. A regression test checks
that both Android providers retain the foreground notification settings.
The MPYC Supabase migration dry run was up to date. December fixtures
stay in the separate local Supabase demo stack. The combined checkout
passed Flutter analysis, 401 app tests, 46 package tests, 25 Worker tests
and the Android debug build.
GitHub main deployed 2d07147 to Cloudflare Worker version
f364e5ee-8b50-417e-98a2-a93d797d4d1d. The public demo and health endpoint
responded, and the live bundle includes both replay step controls.
Chrome verified admin sign-in, Season Calendar and the replay empty state.
The three completed December fixtures remain available in the Razer demo.

## Codex | Razer PC | December demo and race replay

Fast-forwarded feature/december-demo into integration/raceday on December 13.
The [local demo runbook](DECEMBER_DEMO.md)
covers the separate Docker Supabase project and December fixtures.
The seed ran twice with three completed races, four December-only
future dates and 436 track points per completed race. The backend
confirmed a 20-second interval for each boat. The calendar and event
detail panel link to replay, and the shared web/mobile viewer can
step 20 seconds in either direction. The mobile course preview already
existed at c6f20f0. The expanded chart now draws the leg to the configured
finish mark, with a Course 29 regression test. Added mobile Past Races
under Results. Verified all three replays in Chrome and full calendar,
fleet boat and checklist template CRUD against local Supabase, including
immediate removal from the visible lists. The checklist keeps the assigned
database ID after creating the row. Track reads sort chronologically and
page through long sessions.
Checks passed for 382 app tests, 46 package tests, 25 Worker tests,
Android debug and web release. Final checklist change passed analysis,
local web profile build and browser CRUD. The live weather endpoint is
unavailable in the local static server. iOS runtime checks require the Mac.
The Razer demo is available at http://127.0.0.1:8175/ with credentials in
the local project directory. Fixtures belong to the local stack.

**Antigravity · Razer PC · `integration/raceday` · 2026-12-12 20:11 PST · Active-race background GPS tracking (20s DB flush)**

- Added `lib/features/race_mode/application/race_location_settings.dart` (`buildRaceLocationSettings`) so active race tracking in both `SkipperRaceScreen` and `RaceModeScreen` continues in the background while a race is running and stops on finish/DNF/dispose:
  - **Android:** `AndroidSettings` with `intervalDuration: 5s` and `ForegroundNotificationConfig` (`enableWakeLock: true`, `setOngoing: true`), plus `android.permission.WAKE_LOCK` in `android/app/src/main/AndroidManifest.xml` (alongside existing `FOREGROUND_SERVICE` and `FOREGROUND_SERVICE_LOCATION`).
  - **iOS:** `AppleSettings` (`ActivityType.otherNavigation`, `pauseLocationUpdatesAutomatically: false`, `allowBackgroundLocationUpdates: true`, `showBackgroundLocationIndicator: true`), plus `location` in `UIBackgroundModes` and `NSLocationAlwaysAndWhenInUseUsageDescription` in `ios/Runner/Info.plist`.
- Updated `RaceTrackRecorder` (`flushEvery = 20s`) with a pending-buffer timer and `dispose()` so buffered points flush to `track_points` + `live_positions` within 20 seconds even when stationary or in slow air, without leaking timers when stopped.
- Checks on Razer PC: `flutter analyze` (`No issues found!`), `flutter test` (`381/381`, +3 new unit tests in `test/unit/skipper/skipper_checkin_and_tracking_test.dart`), `flutter build apk --debug -t lib/main_mobile.dart` passed; iOS simulator build not run here (macOS required).

---

**Claude · Mac · `claude/qa-mobile-pass` (PR → `main`) · 2026-12-13 00:25 PST · Mobile QA pass, horn fix, real-time race on Course 1**

### Done
- iPhone 18 Pro simulator (signed in as Luke, web_admin) walked through Onshore, RC, Skipper tabs and the RC race flow. Android emulator: signed-out screens only (sign-in, Create account, Forgot password, Watch race, Course 29 demo); the signed-in pass waits for Luke to sign in there.
- Horn: both "Listen for Horn" screens waited for 100 dB but noise_meter tops out near 90.3 dB, so detection could never fire. New `HornDetector` (80 dB held 300 ms). Verified in the simulator: a 2 s tone through the Mac speakers into the Mac mic auto-started the 5-minute sequence (with the threshold temporarily at 65 dB, since laptop speakers peak around 80 dB here; restored to 80 before commit).
- Real-time race: Demo Race Day, Course 1 (1 → X → 1, 1.2 nm, the shortest course using marks 1 and X), manual 5-4-1-0 sequence, gun 23:59:56 PST, six demo boats sailing at real speed, finishes recorded 14:15–17:20, scored and finalized.
- Fixes (see PR): horn threshold; demo fleet now real speed, follows the course once, stops at the finish and outlives the start screen; start-sequence gun wrote an invalid `start_method` so races never went to running for other modes; fleet broadcast popups threw (no Navigator) and never showed; DB timestamps shown in UTC; today's-race providers did not roll over at midnight; Race Timing → Record Finishes back arrow left a black screen; course picker ignored live wind; offline banner under the status bar with debug underline; start clock wrapped; compass needle over the label; home wind arrow direction; home stats overflow; "S_SW"/"1 marks"/"Course 1 — Course 1"/"FINISHE D" labels.
- iOS device: `flutter build ios --release --no-codesign` passes. Signing steps that need the owner are in [IOS_DEVICE_TESTING](IOS_DEVICE_TESTING.md).

### Checks (Mac · Flutter 3.38.5)
- `flutter analyze`: no issues. `flutter test`: all pass (also under `TZ=UTC`). Packages domain, ui, backend_supabase: pass.
- Not run: Worker `npm test` and Edge tests (no Worker or Edge changes).

### Live data touched (test event only)
- Demo Race Day `14b236ef…`: event_date moved to 2026-12-13 after the race crossed midnight; course set to Course 1; one manual fix of session_status/started_at during the race (the bug above); results finalized. race_starts rows from the horn test (one postponed) and the race. Demo live_positions/track_points for the six DEMO boats.

### Next steps
1. Luke signs in on the Android emulator; then the signed-in Android pass and the push end-to-end test.
2. Owner signs into Xcode and registers his iPhone (guide above), then `flutter run --release -d <iphone>`; test horn detection with a real horn.
3. Delete or reset the Demo Race Day test data when testing ends.
4. Follow-ups noticed, not fixed: `connectivity_plus` reports offline in the simulator after a hot restart; "Race 1 of 3" counts postponed starts; demo live_positions keep status `racing` after the boat stops (status only goes over the broadcast channel); boats and marks are both red pins on Apple Maps.

---

**Antigravity · Razer PC · `main` & `integration/raceday` · 2026-12-12 20:01 PST · Plain blue burgee across app**

- Merged `origin/main` (`25e4d87`, PR #25 FCM push notifications) into `integration/raceday`.
- Replaced `assets/images/burgee.png` (the California bear-flag MPYC burgee) with a plain marine-blue burgee PNG (1024×1024 RGBA) used everywhere in the app (`login_screen.dart`, `web_scaffold.dart`, `club_access.dart`, `ClubBranding.mpyc.logoAsset`).
- Enabled `remove_alpha_ios: true` in `pubspec.yaml` (`flutter_launcher_icons`) and regenerated all Android (`mipmap-*`, `drawable-*`, `android12splash.png`), iOS (`AppIcon.appiconset` in RGB, `LaunchImage.imageset`), Web (`favicon.png`, `icons/Icon-*.png`, `splash/img/*`), and Windows (`app_icon.ico`) assets, preserving `LaunchScreen.storyboard` `scaleAspectFit` and 64pt margins.
- Checks: `flutter analyze` (`No issues found!`), `flutter test` (`378/378`), Worker `npm test` (`25/25`).

---

**Claude · cloud · `claude/project-thread-qo52up` (PR #25, merged to `main` as `25e4d87` and deployed) · 2026-12-12 19:55 PST · Push notifications (Option A, owner-approved)**

### Done
- Owner chose FCM for iOS + Android ([plan](PUSH_NOTIFICATIONS_PLAN.md), [setup runbook](PUSH_SETUP.md)).
- Supabase migration `20261213033740_push_notifications.sql` (applied to live 2026-12-13 03:37 UTC, Luke-approved; repo file renamed to match the remote version): `push_tokens` app_version/last_seen_at, `register_push_token` RPC, `notification_preferences`, `push_outbox`, audience helpers, triggers on fleet_broadcasts / fleet_notifications / race_events.course_id / boat_crew_assignments / event_crew_slots / incidents / maintenance_requests.assigned_to / weather_alerts, `enqueue_race_reminders`, service-role-only `claim_push_batch` / `complete_push`, board `push_outbox_summary`, pg_net ping to the Worker via Vault secrets.
- Worker `cloudflare/src/push.js`: WebCrypto RS256 service-account JWT, FCM HTTP v1 fan-out, dead-token pruning, `POST /api/push/dispatch` (bearer secret), `scheduled` handler; cron `* * * * *` in wrangler.jsonc and club builds. No-op until secrets are set.
- Flutter: `firebase_core` 5.1 + `firebase_messaging` 17.0 (push only); `lib/core/push/` (config from dart-defines, safe route parsing, PushService), `PushListener` in `main_mobile.dart` (register on sign-in, deleteToken on sign-out, tap → go_router, foreground snack bar). MPYC builds default to the existing `mpyc-raceday` Firebase project (owner confirmed it is set up for notifications, 2026-12-12 19:22 PST); other clubs pass FIREBASE_* defines.
- Native: Android POST_NOTIFICATIONS + default channel; iOS `Runner.entitlements` (aps-environment development, CODE_SIGN_ENTITLEMENTS in all 3 configs), UIBackgroundModes remote-notification.

### Checks (cloud container · Flutter 3.38.5 · Node 22)
- `flutter analyze`: no issues. `flutter test`: 378 passed (6 new). Packages: domain 32, ui 5, backend_supabase 8.
- Worker `npm test`: 24 passed (6 new). Edge tests: 5 passed.
- `flutter build web --release -t lib/main_web.dart`: passed.
- SQL in PGlite with Supabase stubs (auth, vault, pg_net, storage): push_test 21/21, rls_test 31/31, viewer_mode_test 10/10.
- Mac at 3b66432: Android debug APK passed; `pod install` passed (needs LANG=en_US.UTF-8 with CocoaPods 1.17); xcodebuild for a booted iPhone 18 Pro passed (generic `flutter build ios --simulator` hits the known Xcode 27 arch issue); app opens to sign-in on the API 36 emulator with push off. Since then FirebaseInitProvider is removed from the manifest (Dart init only) to drop the "no default options" warning; re-check the APK.

### Console setup done (2026-12-12 19:25-19:30 PST, via Luke's Mac Chrome; no secret values here)
- Firebase project `mpyc-raceday` (sender 856196031997): FCM v1 enabled; apps `org.sailsc.raceday` registered for Android and iOS. MPYC builds default to these client values (`lib/core/push/push_config.dart`).
- GCP service account `raceday-push-sender@mpyc-raceday.iam.gserviceaccount.com`, role Firebase Cloud Messaging API Admin only. JSON key is on Luke's Mac at `~/Downloads/mpyc-raceday-9635ea012161.json` (never commit or paste it).
- Apple team Pitter Patter Diving LLC (`S3KNRH23V4`, owner-approved): App ID `org.sailsc.raceday` with Push Notifications + Time Sensitive Notifications; APNs auth key "RaceDay APNs", Key ID `5HL9WHCX25`, sandbox + production, file `~/Downloads/AuthKey_5HL9WHCX25.p8` (Apple will not re-download it; keep a backup).

### Next steps (in order)
1. Done: APNs key `5HL9WHCX25` (team `S3KNRH23V4`) uploaded to both development and production slots for iOS app `org.sailsc.raceday` in Firebase (verified 19:34 PST).
2. Done 2026-12-13: migration applied to live Supabase (Luke approved). pg_net 0.20.4 present. Vault secrets `push_dispatch_url` / `push_dispatch_secret` not set yet, so delivery relies on the Worker cron until they are.
   - Worker deployed 2026-12-13 from f0d092f (Mac, mpyc-raceday-cf-trial clone, branch push-deploy): mpyc-raceday-trial version 932d30a0-0a95-41db-b5fb-4c0f00a6938a, cron `* * * * *` registered, /api/health ok, dispatch returns 401 unauthenticated. Worker secrets FCM_SERVICE_ACCOUNT_JSON / SUPABASE_SERVICE_ROLE_KEY / PUSH_DISPATCH_SECRET set 2026-12-13 (Luke asked; dispatch secret on the Mac at ~/.raceday-push-dispatch-secret). BUT the `main` deploy workflow (.github/workflows/cloudflare-deploy.yml) redeployed main three times after 932d30a0, so the live Worker lacks push code (dispatch 404, cron errors "no scheduled()") until PR 25 lands on main.
3. Done (secrets set). Original note: Worker secrets on `mpyc-raceday-trial` from `cloudflare/` on the Mac: `npx wrangler secret put FCM_SERVICE_ACCOUNT_JSON < ~/Downloads/mpyc-raceday-9635ea012161.json`, `SUPABASE_SERVICE_ROLE_KEY` (owner pastes), `PUSH_DISPATCH_SECRET` (new random string). Then deploy the Worker from the merged branch so the cron and `/api/push/dispatch` exist. Optional instant ping: Vault secrets `push_dispatch_url` = `https://mpyc-raceday.app/api/push/dispatch` and `push_dispatch_secret` (PUSH_SETUP.md step 3).
4. End-to-end test: Android emulator `google_apis_playstore` image (separate Android thread set one up on the Mac) and iOS Simulator; sign in, allow notifications, insert a `fleet_broadcasts` row, watch `push_outbox` and Worker logs.
5. Follow-ups: FID migration (getToken deprecated in firebase_messaging 17), add `com.apple.developer.usernotifications.time-sensitive` entitlement if time-sensitive interruption level is wanted, preferences screen, overdue water check-in alert rule.

---

## Previous checkpoint

**Antigravity · Razer PC · `main` & `integration/raceday` · 2026-12-12 19:55 PST · Demo overtaking & 2px trails**

- `Deploy to Cloudflare` GitHub Action run `49063323742` on `main` (`89683f9`) passed in 1m47s after updating `CLOUDFLARE_API_TOKEN`.
- `web/watch/race.mjs`: tuned boat base `speeds` and added per-phase `legProfiles` (early beat, late beat, rounding, downwind/reach) so both Class A (`3 -> 1 -> 7`) and Class B (`9 -> 5 -> 9 -> 10 -> 9`) actively overtake and trade leaderboard positions across legs.
- `web/watch/screen.mjs`: narrowed boat trailing lines to `2px` (`stroke-width: 2`, outer casing reduced from `4.5` to `2.8` at `0.28` opacity).
- `cloudflare/test/broadcast.test.js`: added `"boats change leaderboard positions during the race in both classes"`; Worker `npm test` passes (`19/19`).

---

**Antigravity · Razer PC · `main` & `integration/raceday` · 2026-12-12 19:45 PST · Demo merged to `main` & deployed**

- Merged `origin/integration/raceday` and `origin/main` (preserving `AGENTS.md` / Mac Android emulator docs from PR #26), added a **Restart** button to `/watch/?demo=1` (`web/watch/index.html`, `screen.css`, `screen.mjs`) that resets the simulated demo clock to `−01:00` before Class A start, and pushed both `integration/raceday` and `main`.
- Checks: `flutter analyze` clean, `flutter test` (`372/372`), Worker `npm test` (`18/18`), `npm run build:web` passed with `.env` CARTO key.
- Deployed Cloudflare Worker Version ID `759a6610-19bf-4d0c-b82e-1bd7e9eb1d91` to `mpyc-raceday.app` (also triggered `.github/workflows/cloudflare-deploy.yml` on `main`).

---

**Claude Code · Razer PC · `integration/raceday` · 2026-12-12 · `/watch/` demo look, 10 boats**

- `web/watch/race.mjs`: 10 boats (added Tern, Wildcat, Saltwind, Halcyon; classes `AAABBBAABB`). Devices 1-14 keep their order and boats so the 14 simulator sign-ins and `club_access.dart` mapping still match. Skippers of boats 7-10 are devices 15-18. Each boat has its own lane and tack width, and frames carry the whole track from the start gun plus `entries`.
- `web/watch/screen.mjs`: one colour per boat for hull, track and standings chip. Class headers keep their class colours. Smaller hulls, no numbered labels on the map, full tracks with a dark casing. The finished count uses `entries`.
- Checks: a full simulated race has all 10 finishing. Headless Edge screenshots at prestart, mid-race and finish look right. `79b8be6` broke three Worker tests that pinned six boats and 14 devices. The follow-up commit updated them and kept the current point at the end of a prestart track. Worker `npm test` now passes 18/18.

---

**Claude Code · Razer PC · `integration/raceday` · 2026-12-12 · CARTO key for `/watch/` demo**

- `/watch/` requested CARTO tiles without `?key=`, so the live demo showed "API KEY REQUIRED" watermarks.
- `web/watch/screen.mjs` now has a `__CARTO_BASEMAPS_API_KEY__` placeholder. `cloudflare/build-web.js` stamps the key into `build/web/watch/screen.mjs` after the Flutter build and fails if the placeholder is missing. The key never enters git.
- Checks: `npm run build:web` with the `.env` key passed and staged `watch/screen.mjs` holds the key. Worker `npm test` passed.
- With owner approval, deployed Worker version `03ec3b42-a1e6-499a-81dd-b13ad817c15b` to mpyc-raceday.app. Live `/watch/screen.mjs` carries the key and a keyed tile returns 200 PNG.

---

## Claude · Mac · `main` (no commits) · 2026-12-12 18:58 PST · Android emulator set up on the Mac

### Done
- Installed an Android toolchain on the Mac (M5, macOS 26.7). Nothing was installed before.
  - JDK: Temurin 21.0.13 via mise (`mise where java@temurin-21.0.13+9.0.LTS`), not activated globally. Flutter 3.38.5 points at it via `flutter config --jdk-dir`.
  - Android SDK at `~/Library/Android/sdk` (cmdline-tools latest, platform-tools, emulator 37.3, platforms 35 and 36, build-tools 36.0.0, CMake 3.22.1). Licenses accepted. Bootstrap `sdkmanager` came from the Homebrew cask `android-commandlinetools`.
  - AVD `RaceDay_Pixel_API36`: Pixel 8, Android 36, `google_apis_playstore` arm64 image (has Play services, needed for FCM push tests).
- `ANDROID_HOME` and `JAVA_HOME` are not exported in the shell profile. Flutter finds both from its own config; for `adb`/`emulator` use the full paths below.

### Checks run (Mac · Flutter 3.38.5 via mise)
- `flutter build apk --debug -t lib/main_mobile.dart`: passed (first build 5.5 min, Gradle downloaded platform 35 and CMake). This closes the open item to verify Android after removing `com.google.gms.google-services`.
- `flutter run -d emulator-5554 -t lib/main_mobile.dart --dart-define-from-file=.env`: app installs and opens the sign-in screen with no Flutter errors in logcat. The first run lost the debugger connection (DDS "connection refused") but the app kept running; the second run attached normally with hot reload and DevTools.
- `flutter doctor` still prints "Android license status unknown". The licenses are accepted (`~/Library/Android/sdk/licenses`); newer cmdline-tools dropped the `--licenses` flag that Flutter 3.38 uses to check them.
- Skipped: signed-in walkthrough on Android, release APK.

### How to run Android on the Mac
```
~/Library/Android/sdk/emulator/emulator -avd RaceDay_Pixel_API36 &
mise exec flutter@3.38.5 -- flutter run -d emulator-5554 -t lib/main_mobile.dart --dart-define-from-file=.env
```

### Next steps
1. Signed-in Android walkthrough (all four modes) on the emulator.
2. Push notifications: the AVD uses a Play Store image so FCM can be tested once push is wired up.
3. A stray worktree `../raceday-android` (detached at `4ba40f0`, only macOS xcconfig noise) was left by an earlier session. Remove with `git worktree remove --force ../raceday-android` if unused.

---

**Antigravity · Mac · `main` & `integration/raceday` · 2026-12-12 18:22 PST · Pure Cloudflare + Supabase, Firebase completely removed, merged to `main`**

### Done (since `ded3b96`)
- **Removed all remaining Firebase artifacts & workflows:**
  - Deleted `.github/workflows/firebase-deploy.yml`, `.firebaserc`, `firebase.json`, `firestore.rules`, `firestore.indexes.json`, `firestore-tests/`, `functions/`, `android/app/google-services.json`, `ios/Runner/GoogleService-Info.plist`, and legacy Firestore seed scripts in `scripts/seed_*.js` (kept `scripts/recalc_distances.js` and `scripts/supabase/generate_course_seed.py`).
  - Removed `com.google.gms.google-services` Gradle plugin from `android/app/build.gradle.kts` & `android/settings.gradle.kts`, and Firebase Analytics meta-data from `android/app/src/main/AndroidManifest.xml`.
  - Removed dead `backend == 'firebase'` validation bypass in `lib/core/app_config.dart`, updated Firestore copy in `lib/features/admin/presentation/web/system_settings_page.dart`, cleaned stale Firestore comment in `lib/features/rc_race/data/rc_race_repository.dart`, and updated `.gitignore` & `AGENTS.md`.
- **Pure Cloudflare + Supabase CI:**
  - Rewrote `.github/workflows/backend-tests.yml` to run Cloudflare Worker tests (`cloudflare`: `npm ci && npm test`) and Supabase Edge Function tests (`node --test supabase/functions/tests/*.test.mjs`) on PRs and pushes to `main`.
  - Kept `.github/workflows/flutter-ci.yml` running Flutter analysis, unit/widget tests, all 3 package test suites, and release web build on PRs and pushes to `main`.
- **Merged `integration/raceday` into `main`** with owner approval and closed the 5 superseded PRs (`#2`, `#21`, `#22`, `#23`, `#24`).

### Checks run (Mac · Flutter 3.38.5 · Xcode 27.2 · Node 26)
- `flutter pub get` & `flutter analyze`: passed (`No issues found!`).
- `flutter test`: passed (`372/372`).
- Package tests: `raceday_domain` (`32/32`), `raceday_ui` (`5/5`), `raceday_backend_supabase` (`8/8`).
- Cloudflare Worker (`npm test`): passed (`18/18`).
- Supabase Edge (`node --test supabase/functions/tests/*.test.mjs`): passed (`5/5`).
- `flutter build web --release -t lib/main_web.dart`: passed (`✓ Built build/web`).
- iOS Simulator build (`pod install` + `xcodebuild -destination id=0BFA98FA-61F8-4794-9075-8795D50CAF74 build`): passed (`** BUILD SUCCEEDED **`).
- Skipped: Android APK rebuild after removing `google-services` plugin (verify on Razer PC on next Android build); automatic Cloudflare deploy workflow in GitHub Actions (add once `CLOUDFLARE_API_TOKEN`/`CLOUDFLARE_ACCOUNT_ID` GitHub secrets are configured, or continue manual `npm run deploy` in `cloudflare/`).

### Next steps
1. Verify Android debug build on Razer PC (`flutter build apk --debug -t lib/main_mobile.dart`) after removing `com.google.gms.google-services`.
2. Clean up temporary `Demo Race Day` event and temporary RBAC test grants in Supabase when testing ends.
3. Configure iOS physical-device signing / TestFlight and optionally add a Cloudflare Worker deploy GitHub Action once secrets are set.
4. Supply live Clubspot key + club ID in System Settings for first live roster preview, and test real signup confirmation + password reset email round trip.

---

## Previous checkpoint (`ded3b96` / `799678f`)

**Antigravity · Mac · `integration/raceday` · 2026-12-12 17:43 PST · Signed-in iOS E2E walkthrough & UI fixes complete**

### Done (rebased onto `ea2c240`)
- **Full signed-in E2E iOS Simulator walkthrough (`iPhone 18 Pro`, iOS 27.2, signed in as `luke` Admin):**
  - Tested all 4 modes end-to-end (Onshore, Race Committee, Skipper, Crew) across every bottom tab plus 15 secondary routes (`/profile`, `/live-wind`, `/checklists`, `/incidents/browse`, `/maintenance/feed`, `/maintenance/report`, `/rules`, `/rules/advisor`, `/rules/definitions`, `/race-mode`, `/rc-race-history`, `/demo`, `/skipper-profile`, `/crew-profile`, `/mode-switcher`), with zero Flutter runtime errors or exceptions (`ERROR_COUNT: 0`).
  - Verified live **Apple Maps (`apple_maps_flutter`)** inside both **Onshore → Live** and **RC → Home** during an active `Demo Race Day` event with simulated Monterey Bay GPS (`36.6022, -121.8899` → `36.6035, -121.8885`): renders Monterey Bay, all 4 MPYC marks, and live boat pin (`1 live`) cleanly.
  - Verified live iOS location permission prompt, **Live Wind + GPS** distance calculation (`2.10 nm from Monterey Regional Airport, GPS accuracy: 5m`), and **Race Mode** live GPS tracking (`0.10 NM`, 2 points, dark sun-readable mode, wakelock).
- **iOS & mobile UI bugs caught and fixed:**
  - `ios/Runner/Base.lproj/LaunchScreen.storyboard`: switched `LaunchImage` from `contentMode="center"` (which zoomed the 7296×7216 burgee 20× on startup) to `contentMode="scaleAspectFit"` with 64pt horizontal margins.
  - `lib/features/weather/presentation/mobile/weather_dashboard_screen.dart`: removed duplicate `"Wind from ..."` label below `WindCompassWidget`.
  - `lib/features/weather/presentation/mobile/live_wind_screen.dart`: fixed low-contrast `kts`/`mph` `SegmentedButton` on the dark navy AppBar (white foreground, crisp border, distinct selected/unselected backgrounds).
  - `lib/features/auth/presentation/mobile/profile_screen.dart`: uppercased avatar initials (e.g., `L` instead of `l` for `luke`).
  - `lib/features/race_mode/presentation/mobile/race_mode_screen.dart`: added a clean centered `Ready to Track` idle hero above `Start GPS Tracking` instead of empty whitespace.
  - `lib/features/home/presentation/mobile/home_screen.dart`, `rc_home_screen.dart`, `rc_timing_screen.dart`, `skipper_home_screen.dart`, `spectator_screen.dart`: replaced semi-transparent `Card(color: statusColor.withValues(alpha: ...))` (which let Material 3 card shadows bleed through as muddy grey) with opaque `Color.alphaBlend(statusColor.withValues(alpha: 0.08), Theme.of(context).colorScheme.surface)`.

### Checks run (Mac · Flutter 3.38.5 · Xcode 27.2 · iOS 27.2 Simulator)
- `flutter analyze`: passed (`No issues found!`).
- `flutter test`: passed (`369/369` after rebase onto `ea2c240`).
- Signed-in iOS Simulator walkthrough on `iPhone 18 Pro`: 26+ screens verified via screenshots and VM Service `Flutter.Error` listener (`0` errors).
- Skipped: physical iOS device signing / TestFlight; no push to `main` or production deploy.

### Next steps
1. Clean up any leftover `Demo Race Day` test event and temporary RBAC test grants when testing ends.
2. Configure iOS physical-device signing / Bundle ID / TestFlight when ready for device testing.
3. Supply live Clubspot key + club ID in System Settings for first live roster preview, and test real signup confirmation + password reset email round trip.
4. Port remaining server functions to Worker routes/cron (`send-crew-notification`, push sender for `weather_alerts`/`broadcasts`).

---

## Codex | Razer PC | RBAC verification

With owner approval, deployed migration 20261213030000 and Worker
f6d25e3d-3cdc-40dc-8141-78ad856e5e96. Release JS matched. Six new live
single-role accounts, seven active grants including two full Web Admins.
All 14 simulator accounts still have zero grants. Credentials are local
to the Razer Windows user under LocalAppData/RaceDay/RoleTests only.
These are live privileges. Revoke the test grants when testing ends.
All six sign-ins, role reads, directory visibility and admin-only applicant
list passed against MPYC. Chrome showed the web dashboard for the three
web roles and mobile-only notice for the remaining three. Dashboard links
and sidebar now use the route guard. Chrome retest passed for all three web
roles, including direct /members denial for Club Board and RC Chair.
No main push or mobile distribution.

Flutter pub get, analysis, 369 app tests, 45 package tests, 18 Worker tests,
5 Edge tests, Android debug and release web builds passed. No iOS on Razer.
Isolated PGlite with stub Auth/Vault passed signup, public race, Clubspot,
31 RLS checks, 10 viewer checks and active_membership_test.sql for six roles,
suspension, reactivation, stale duty, unlinking and deletion.

## Codex | Razer PC | Clubspot roster

Owner approved deployment with no real or fictional MPYC roster additions.
Applied migration 20261213020000, deployed clubspot-roster and Worker
40d2fbf0-35f6-4643-8281-d174eccf6c3d. Release JS matched and Supabase
health passed. [Runbook](CLUBSPOT.md). The old Firebase sync URL is removed.
No key configured and no calls to the live Clubspot API. Live SQL preview
via service RPC returned two eligible and three held, with zero imported
rows or syncs. Anonymous and authenticated demo requests denied on the Edge
Function. No interactive admin login performed. Test the first actual source
preview when the owner supplies the key and club ID through System Settings.
Keep Supabase email and approval. No boat registration, SSO or scoring work.

Checks passed: Flutter pub get, analysis, 371 app/widget tests, 45 package
tests, 18 Worker tests, 5 Edge handler tests, Android debug and release web
builds. Isolated PGlite with stub Vault and Auth tested signup, broadcast,
roster import, repeat import, change detection and role preservation.
No iOS build on Windows. No main push.

## Codex | Razer PC | Course 29 release

Merged 29b4501 into integration/raceday and deployed mpyc-raceday-trial
version 6845eaec-ce62-4922-9453-0c946712d87a after owner approval.
https://mpyc-raceday.app/watch/?demo=1 loops at 10x, no login. Chrome verified
six boats, fullscreen playback, both mobile landing buttons, second spectator,
test device 11 login and the separate /watch/ idle state. No real race enabled.
Keep controls local. Next test with actual GPS uploads in staging.
Supabase
migrations 20261213010000 and 20261213010100 applied. All 14 test accounts
created with unique passwords and verified via the Auth API, each with zero
club memberships. No credentials in Git. See cloudflare/README.md.
Flutter analyze clean, 369 Flutter tests, 45 package tests and 18 Node
tests passed. Release web and Android debug builds passed, isolated PGlite
signup and public race tests passed. iOS build requires the Mac.

## Previous local checkpoint (superseded by the release above)

Based on c010a9a (Mac). Owner requested local build and testing only.
No production migration, Worker deployment, real race publication or native
device sign-in. Keep the other checkpoints below. See cloudflare/README.md
for the local simulator and approval boundary.

- Start with npm run simulate from cloudflare. Open http://127.0.0.1:8789/sim/
  and /watch/. Two spectator clients receive delayed frames. There are 14
  software actors, no native OS emulation. The simulator never contacts
  Supabase. The standard Flutter login build still points at its configured
  backend. Do not sign in to view the race.
- Production path prepared separately: opt-in event via Public broadcast in
  event detail, Worker /api/race and migration 20261213010000. Check this
  against staging with actual skipper uploads before a release. Only the
  simulator shows class standings and finish times.
- Checks: pub get, analyze, 368 Flutter tests, 45 package tests, 17 Node tests,
  release web and Android debug builds passed. Signup and broadcast SQL tests
  passed in isolated PGlite with mock Supabase schemas. Chrome tested local
  login button, mobile landing, controls, delayed finishes, full screen and
  mocked real/idle displays. No iOS build on Razer.

---

## Previous checkpoint (`c010a9a`)

**Antigravity · Mac · `integration/raceday` · 2026-12-12 16:28 PST · iOS Simulator build & Apple Maps verified**

### Done (since `6482282`)
- **Mac Flutter toolchain:** Installed CI-pinned Flutter `3.38.5` via `mise` (`~/.local/share/mise/installs/flutter/3.38.5/bin/flutter`; Homebrew `3.50.1` still fails `flutter pub get` on `freezed`/`test` SDK pins).
- **iOS CocoaPods & Xcode 27.2 fixes:**
  - Updated `ios/Podfile` `post_install` to enforce `IPHONEOS_DEPLOYMENT_TARGET >= 15.0` across all pod targets (Xcode 27.2 errors on pod targets `< 15.0` such as `DKImagePickerController`, `google_maps_flutter_ios`, `SwiftyGif`, `Flutter`, etc.).
  - Ran `pod install --project-directory=ios` (24 pods installed cleanly, including `apple_maps_flutter 0.0.1` and `google_maps_flutter_ios 0.0.1`), updated `ios/Podfile.lock`, and dropped stale pre-Supabase Firebase SwiftPM `Package.resolved` files under `ios/Runner.xcodeproj` and `ios/Runner.xcworkspace`.
- **iOS Simulator build, launch & native Apple Maps verification (`iPhone 18 Pro`, iOS 27.2):**
  - Built and launched `lib/main_mobile.dart --dart-define=BACKEND=supabase` on `iPhone 18 Pro` (`0BFA98FA-61F8-4794-9075-8795D50CAF74`): Supabase initialized cleanly (`Supabase init completed`), login screen rendered cleanly, zero `GMSServices` / Google Maps iOS API key errors at startup.
  - Added and ran `integration_test/ios_map_smoke_test.dart` on `iPhone 18 Pro` and visually verified native `AppleMap` (MapKit) rendering Monterey Bay, MPYC start/course marks, and blue course polyline with zero API key and zero runtime errors.
- **Xcode 27.2 + Flutter 3.38.5 note:** Generic `flutter build ios --simulator` (`ARCHS="arm64 x86_64"`) hits a Flutter 3.38.5 `UnpackDarwin.thinFramework` bug on Xcode 27.2 where `lipo -verify_arch arm64 x86_64` exits 1 (`-verify_arch requires exactly one input file`; fixed in newer Flutter SDKs). Targeting a booted arm64 simulator directly (`flutter run -d <UDID>`, `flutter test integration_test/... -d <UDID>`, or `xcodebuild -destination id=<UDID>`) sets `ARCHS=arm64` and succeeds cleanly.

### Checks run (Mac · Flutter 3.38.5 · Xcode 27.2 · CocoaPods 1.17.0)
- `flutter pub get`: passed.
- `pod install --project-directory=ios`: passed (24 pods).
- `flutter analyze`: passed (`No issues found!`).
- `flutter test`: passed (`368/368`).
- Package tests: `raceday_domain` (`32/32`), `raceday_ui` (`5/5`), `raceday_backend_supabase` (`8/8`).
- Cloudflare `node --test test/weather.test.js`: passed (`6/6`).
- `xcodebuild -workspace ios/Runner.xcworkspace -scheme Runner -configuration Debug -destination id=0BFA98FA-61F8-4794-9075-8795D50CAF74 build`: passed (`** BUILD SUCCEEDED **`).
- `flutter test integration_test/ios_map_smoke_test.dart -d 0BFA98FA-61F8-4794-9075-8795D50CAF74`: passed (`1/1`); live `AppleMap` Monterey Bay screenshot visually verified.
- Skipped: signed-in walkthrough of all 4 mobile modes on iOS Simulator (requires owner sign-in credentials on Simulator); generic `flutter build ios --simulator` (blocked by Xcode 27.2 `lipo -verify_arch` multi-arch bug in Flutter 3.38.5); physical iOS device signing / TestFlight; no push to `main` or production deploy.

### Next steps
1. Sign in on the `iPhone 18 Pro` iOS Simulator (`flutter run -d 0BFA98FA-61F8-4794-9075-8795D50CAF74 -t lib/main_mobile.dart --dart-define=BACKEND=supabase`) and walk all 4 modes (Onshore → Live, RC → Home, Skipper, Crew) to confirm live Supabase data + Apple Maps in every screen.
2. Walk every web page on `https://mpyc-raceday.app/?web=1` signed in as admin (including `/reports`) and test a real signup confirmation + password reset email round trip.
3. Configure iOS physical-device signing / Bundle ID / TestFlight when ready for device testing.
4. Port remaining server functions to Worker routes/cron (`send-crew-notification`, push sender for `weather_alerts`/`broadcasts`, Clubspot member sync writer).

---

## Previous checkpoint (`6482282`)

**Antigravity · Razer PC · `integration/raceday` · 2026-12-12 16:10 PST · HANDOFF TO CLAUDE (MAC) FOR iOS**

### Done (since `6b7e13e`)
- **Native mobile maps (`RaceMapView`):**
  - Created `lib/shared/widgets/race_map_view.dart`: uses `google_maps_flutter` on Android, `apple_maps_flutter` (MapKit, no API key needed) on iOS, and `flutter_map` (CARTO tiles + `userAgentPackageName: 'org.sailsc.raceday'`) on web/desktop.
  - Wired all 5 mobile map widgets to `RaceMapView`: `spectator_screen.dart`, `rc_home_screen.dart`, `rc_running_step.dart`, `course_map_widget.dart`, and `race_replay_viewer.dart`.
  - Android: added `com.google.android.geo.API_KEY` manifest placeholder in `android/app/src/main/AndroidManifest.xml` injected from `GOOGLE_MAPS_ANDROID_API_KEY` (env var or repo-root `.env`) in `android/app/build.gradle.kts` (key is never committed).
  - iOS: added `io.flutter.embedded_views_preview = true` in `ios/Runner/Info.plist` and uncommented `platform :ios, '15.0'` in `ios/Podfile`. `ios/Runner/AppDelegate.swift` confirmed free of Firebase imports.
- **Real CARTO map & stationary marks for `/watch/` (demo + live) and real marks for mobile `DemoGpsService`:**
  - Replaced fake schematic SVG coastline in `web/watch/screen.mjs` with Web Mercator CARTO Voyager basemap tiles (`basemaps.cartocdn.com`) in a static `<g id="static-layer">` locked to the course marks so marks never move or flicker; only boats and trails redraw on `<g id="dynamic-layer">`.
  - Updated `lib/features/demo/demo_gps_service.dart` to load real club marks from Supabase (`marks` + selected `courses.sequence`) so demo boats sail the real course marks on Google Maps (Android), Apple Maps (iOS), and CARTO (web/desktop).
  - Deployed Worker Version ID `47bdc69b-0c8e-432c-899b-f8a7968568cf` to `mpyc-raceday.app` (`flutter analyze` clean, Worker `npm test` passed, web release built).
- **CI deployment switched to Cloudflare:**
  - Added `.github/workflows/cloudflare-deploy.yml` (`push` to `main` + `workflow_dispatch`): runs `flutter pub get`, Worker `npm ci && npm test`, `npm run build:web` (`CARTO_BASEMAPS_API_KEY`), and `npm run deploy` (`CLOUDFLARE_ACCOUNT_ID` + `CLOUDFLARE_API_TOKEN`, both verified in GitHub Secrets).
  - Switched `.github/workflows/firebase-deploy.yml` to manual `workflow_dispatch` only so merging `integration/raceday` into `main` will deploy Cloudflare instead of legacy Firebase.
- **On-Water Safety Check-In / Check-Out (Skipper, Crew, RC):**
  - Added & applied Supabase migration `supabase/migrations/20261213021500_water_checkins.sql` (`public.water_checkins` with club-scoped RLS + Realtime publication; live on `gcwmbckpxspesswvxmeh`).
  - Added `lib/features/water_checkin/` (`WaterCheckinService`, `water_checkin_providers.dart`, `WaterCheckinCard` + live On/Off Water roster sheet with RC "Mark Ashore" override, and 30-minute safety check-in reminder anchored to the first check-in of the day via `flutter_local_notifications` + foreground dialog).
  - Wired into `skipper_home_screen.dart`, `crew_home_screen.dart`, and `rc_home_screen.dart`. Unit tests in `test/unit/water_checkin/water_checkin_test.dart` (`flutter analyze` clean, 372/372 tests passing).
- **Course mini-maps & expandable mark list:**
  - Added `lib/features/courses/presentation/widgets/course_mini_map.dart` (`CourseMiniMap` 60fps GPS-proportional thumbnail + `showCourseMapSheet` draggable bottom sheet with interactive `CourseMapWidget` and ordered Start → marks with PORT/STBD badges → Finish list).
  - Wired into `course_selection_screen.dart`, `course_tab_screen.dart`, and `rc_setup_step.dart`.
- **Android emulator UI fixes & verification (`MPYC_API_36`):**
  - Fixed low contrast on selected `ModeSwitcherScreen` card, duplicate name on `HomeScreen` when no boat is linked, blank `Member #` on `ProfileScreen`, missing empty state on `ChecklistListScreen`, duplicate FAB on empty `IncidentListScreen`, and bottom gesture-bar padding on `RulesHomeScreen`.
  - Verified live on `MPYC_API_36` across Onshore, Race Committee, Skipper, and Crew modes: zero crashes/exceptions, Supabase auth & weather live, native Google Maps renders Monterey Bay + MPYC marks cleanly.

### Checks run
- `flutter pub get`: passed (`google_maps_flutter 2.18.1`, `apple_maps_flutter 1.4.0`).
- `flutter analyze`: passed (`No issues found!`).
- `flutter test`: passed (`368/368`).
- `flutter build apk --debug -t lib/main_mobile.dart --dart-define=BACKEND=supabase`: passed; installed and verified on `MPYC_API_36`.
- Skipped on Razer: iOS `pod install`, `flutter build ios --simulator`, and iOS simulator testing (requires Mac with Flutter 3.38.5). Web Worker was not redeployed after this mobile-only change (`a4d44de8-e67c-40e0-98ab-b3c1f0619155` remains live on `mpyc-raceday.app`).

### Next steps for Claude on Mac
1. Ensure Flutter 3.38.5 is active (CI pin; Homebrew 3.50.1 fails `flutter pub get`).
2. Pull `origin/integration/raceday` in a clean worktree:
   ```sh
   git fetch origin
   git checkout -B integration/raceday origin/integration/raceday
   flutter pub get
   cd ios && pod install && cd ..
   flutter build ios --simulator -t lib/main_mobile.dart --dart-define=BACKEND=supabase
   ```
3. Launch in iOS Simulator, sign in, and verify Apple Maps (`apple_maps_flutter`) renders Monterey Bay + course marks on Onshore → Live and RC → Home, and check all 4 modes.
4. Note: `google_maps_flutter` also brings `google_maps_flutter_ios` into the Podfile; we only instantiate `AppleMap` on iOS, so no Google Maps iOS API key is needed unless iOS fails to link or complains at startup (if so, verify no `GMSServices.provideAPIKey` call is triggered).
5. Commit any iOS fixes + `ios/Podfile.lock` on `integration/raceday`, push, and update this handoff.

---

## Previous checkpoint (`6b7e13e`)

**Antigravity · Razer PC · `integration/raceday` · 2026-12-12 15:35 PST · Deployed & Firebase removed**

### Done
- Fast-forwarded `integration/raceday` to `origin/claude/project-thread-pdaw3c` (`95a7ac5`).
- Migrated remaining Firebase files onto Supabase:
  - `lib/features/reports/presentation/web/reports_page.dart`: all 7 tabs and CSV export now query Supabase (`race_events`, `boat_checkins`, `incidents` + `incident_boats`, `checklist_completions`, `maintenance_requests`, `event_crew_slots`, `boats`, `weather_entries`), scoped by `club_id`.
  - `lib/features/demo/demo_mode_service.dart` & `lib/features/demo/demo_gps_service.dart`: migrated to Supabase (`race_events`, `boats` with `DEMO-` sail prefix, `boat_checkins`, `TrackingRepository`, `live_positions`). Removed `lib/features/race_mode/data/gps_track_service.dart`.
  - `lib/features/race_mode/data/models/race_track.dart` & `lib/features/rc_race/data/models/race_session.dart`: replaced Firestore `Timestamp` with ISO-8601 `DateTime` parsing.
- Removed Firebase runtime & packages:
  - Dropped `Firebase.initializeApp` from `lib/bootstrap.dart` and removed `lib/firebase_options.dart`.
  - Removed `firebase_core`, `cloud_firestore`, `firebase_auth`, `firebase_messaging`, `firebase_storage`, `cloud_functions`, and `firebase_core_platform_interface` from `pubspec.yaml` and updated test mocks (`test/widget_test.dart`, `test/widget/mobile_login_screen_test.dart`).
- Built and deployed the Firebase-free web release to `mpyc-raceday.app` and `mpyc-raceday-trial.luke-5a1.workers.dev`:
  - Current Worker Version ID: `a4d44de8-e67c-40e0-98ab-b3c1f0619155`
  - Previous Worker Version IDs (for `wrangler rollback`): `b27b0239-1b49-4c7a-aaf0-83307de6247f` (at `95a7ac5`), `14550faf-f9a4-4195-985b-38ecbc06de7f` (at `18008bb`).
  - Verified live `/api/health` (`ok: true`), `/api/weather` (8 stations, `MPYC_AMBIENT` + `primary: KMRY`), and `/?web=1` (HTTP 200, serves Flutter web bundle).

### Checks run
- `flutter pub get`: passed (19 Firebase packages removed).
- `flutter analyze`: passed (`No issues found!`).
- `flutter test`: passed (`368/368`).
- Package tests: `raceday_domain` (`32/32`), `raceday_backend_supabase` (`8/8`), `raceday_ui` (`5/5`).
- Cloudflare Worker `npm ci && npm test`: passed (`13/13`).
- `npm run build:web` (after `flutter clean`): passed (`build/web` compiled cleanly without Firebase).
- Skipped: Android debug APK build/emulator test (pending owner confirmation to launch `MPYC_API_36`), iOS simulator build (requires Mac with Flutter 3.38.5), live admin walkthrough of every web page, and live signup/reset email round trip.
- Original Razer checkout `c:\developer\mpyc-raceday` untouched (still preserves local uncommitted `firebase.json`). No push to `main`.

### Next steps
1. Walk every web page on `https://mpyc-raceday.app/?web=1` signed in as admin (including `/reports`) and test a real signup confirmation + password reset email round trip.
2. Build and test Android app on `MPYC_API_36` (`flutter build apk --debug -t lib/main_mobile.dart`) and iOS on Mac once Flutter 3.38.5 is installed.
3. Port remaining server functions to Worker routes/cron: `send-crew-notification`, push sender for `weather_alerts`/`broadcasts`, Clubspot member sync writer (`server_logs` `member_sync`).
4. Clubspot roster seeding per DECISIONS, optional `AMBIENT_APP_KEY`/`AMBIENT_API_KEY` Worker secrets, and PR #21 refactor follow-ups.

---

## Previous handoff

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

Superseded. Work from `main` (see Current state above); the Razer worktree
`C:/developer/mpyc-raceday-integration` and the five-PR snapshot that used to be
here describe 2026-12-12 and are no longer accurate.

## Template for the next checkpoint

Replace the current snapshot as work progresses. Keep unresolved items.

- Date and time with zone, agent, machine, working branch, PR and last code SHA
- Goal, completed work, in-progress files and pending decisions
- Checks run, results, skipped checks and machine-specific follow-up
- Blockers, local-only changes and whether the code was pushed
- Exact next action, target branch and any approvals still needed
