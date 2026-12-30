# MPYC RaceDay

The live MPYC 2027 calendar is in Supabase (`season_series`,
`race_events`, `event_crew_slots`). The website and phones read the
same rows. Keep calendar exports with contact details outside Git and
app bundles. Use synthetic rows to test calendar imports.

[Clubspot roster](CLUBSPOT.md) uses Supabase Vault, the clubspot-roster Edge
Function and the web Sync Dashboard. No key is needed for sample preview.

The MPYC public display is /watch/. For a looping demo use /watch/?demo=1.
The 14 simulator accounts are simulation-only. See cloudflare/README.md.
Six separate Role Test profiles have real MPYC permissions, including one
additional Web Admin. Identify these by the admin-set raceday_role_fixture
Auth marker. Never treat this marker as authorization or a simulator flag.

Member is the default for approved accounts. Signup alone grants no club access.
Web Admin has all dashboard routes, Club Board has reports, and RC Chair has
race operations and maintenance. All three have dashboard, calendar and
profile access. Skipper, Crew and Member use the mobile app. Current RC duty
can grant event privileges without granting dashboard access. Use
lib/routing/route_access.dart for web screens and the Supabase policies
for data access. See supabase/tests/active_membership_test.sql.

[MPYC web login](https://mpyc-raceday.app/?web=1) runs on the mpyc-raceday-trial Worker. The bare domain detects mobile visitors.

Monterey Peninsula Yacht Club uses a shared Flutter and Riverpod app for web
administration and race-day mobile workflows. Race committee members manage
starts, check-ins, finishes and scoring. Skippers and crew participate from
boats. Viewers follow races with access limits. Preserve timing accuracy,
offline behavior and location privacy when changing backends.

| Workspace | Primary checks |
| --- | --- |
| Razer PC, Windows, `C:\developer\mpyc-raceday` | Android SDK, Flutter 3.38.5, Windows, web and backend |
| Mac | Xcode, iOS simulator and devices, macOS, web and backend |
| [GitHub](https://github.com/lkilpatrick/mpyc-raceday) | Branches, pull requests and shared checkpoints |

## Branches

`main` is the integration branch and deploys production on every push.
`integration/raceday` was used to combine PRs #2, #21-#24 on 2026-12-12 and now
matches `main`. Start new work on a fresh branch with a PR into `main`.

## Where to look

| Area | Where |
| --- | --- |
| Entry points | `lib/main_web.dart` (web dashboard), `lib/main_mobile.dart` (phone app), `lib/bootstrap.dart`, `lib/core/app_config.dart` (club config from dart-defines; `BACKEND` defaults to `supabase`) |
| Features | `lib/features/<feature>/{data,domain,application,presentation}` |
| Shared packages | `packages/raceday_domain` (race engine, models, repository interfaces), `packages/raceday_backend_supabase` (Supabase repositories), `packages/raceday_ui` (theme and club branding) |
| Routing and access | `lib/routing/route_access.dart` (web roles), `lib/features/app_mode/application/mode_access.dart` (phone modes) |
| Database | `supabase/migrations` (file names match remote versions), `supabase/tests/*.sql`, `supabase/README.md` |
| Server | `cloudflare/src` (Worker: assets, weather, public race, push dispatch and cron), `supabase/functions/clubspot-roster` |
| Push | `lib/core/push/`, `cloudflare/src/push.js`, [PUSH_SETUP](PUSH_SETUP.md). Firebase Cloud Messaging is the only Firebase dependency |
| Native identity | `org.sailsc.raceday` on Android and iOS |

The SQL migrations, seed and tests in Git describe intended state. Check the
deployed Supabase project and Worker separately before relying on them.

See [current work](HANDOFF.md), [decisions](DECISIONS.md) and [roadmap](ROADMAP.md).
