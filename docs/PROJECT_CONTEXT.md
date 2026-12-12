# MPYC RaceDay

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

## Integration branch

The five PRs listed in [HANDOFF](HANDOFF.md) are combined on
`integration/raceday`. The Razer worktree is `C:/developer/mpyc-raceday-integration`.
The main checkout still has local Firebase Hosting cache changes.
The native project IDs match the Flutter Firebase options for Android and iOS.
The default local build uses Firebase. Cloudflare builds enable Supabase for
migrated repositories including RC session selection and live maps. The web
router and admin login still depend on Firebase Auth.
Verify event selection and identity across both backends before any cutover.

## Where to look

| Area | Baseline on main at 8c8c289 | Development direction |
| --- | --- | --- |
| Flutter | `lib/main.dart`, features under `lib/features` | #21 adds mobile/web entrypoints, shared race logic in `packages/raceday_domain` and branding in `packages/raceday_ui` |
| Identity and data | Firebase Auth, Firestore rules and indexes, Storage | #22 adds Supabase Auth, Postgres, club-scoped row-level security and Realtime. Storage migration remains to verify |
| Server operations | `functions/src/index.js` handles Clubspot, verification, reminders, notifications and weather | #24 trials a Worker for health and weather. Inventory remaining functions before retiring Firebase |
| Web delivery | `firebase.json` and `.github/workflows/firebase-deploy.yml` | #24 serves Flutter assets with SPA fallback. Check cache headers and CARTO configuration |
| Native identity | Platform configuration differs by branch | #2 Android and #23 iOS target `org.sailsc.raceday`. Verify signing, service registrations and existing install upgrades |

On the integration branch read `lib/bootstrap.dart`, `lib/core/app_config.dart` and
`supabase/README.md`. Firebase still initializes. The build flag
`--dart-define=BACKEND=supabase` selects migrated features only. Confirm the
configured environment before running connected tests. The SQL migrations,
seed and tests in Git describe intended state. Check deployed state separately.

See [current work](HANDOFF.md), [decisions](DECISIONS.md) and [roadmap](ROADMAP.md).
