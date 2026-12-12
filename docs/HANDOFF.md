# RaceDay handoff · 2026-12-12

**Claude Code · cloud · `claude/project-thread-pdaw3c` (PR #22) · 2026-12-12 14:10 PST · WIP**

- Merged `origin/integration/raceday` up to `18008bb` (Codex handoff) into this branch.
  Claude now works Luke's priorities from that brief: Resend SMTP via
  Cloudflare DNS, verify signup/reset/first admin, integrate Phase 3,
  plan Clubspot roster seeding, keep migrating Firebase. Integration
  should merge this branch.
  On top of it this branch adds Phase 3 work not yet in integration:
  `DomainCoursesRepository` (mark/wind-group codes ↔ ids, broadcasts),
  `DomainBoatCheckinRepository` (check-ins, fleet, CSV import, fleet
  definitions), and the last direct Firestore calls in the RC flow
  (start sequence demo check, start sync, individual recall; course tab
  "today" card) now go through `RcRaceRepository`.
- Supabase: `claim_membership_on_sign_in` was applied, then disabled by
  `disable_claim_my_membership` (execute revoked) because it bypassed the
  club-admin approval in `club_signup`. Files are in supabase/migrations.
- Checks at this commit: flutter analyze clean, 352 app tests, domain,
  backend and ui package tests passed. Android, iOS and web builds not run
  here (cloud container).
- Ownership (Luke, 2026-12-12 13:59 PST): this branch owns moving the
  remaining screens off Firestore/FirebaseAuth (skipper, crew, app_mode
  hubs, home, race mode, admin, reports, weather, maintenance, checklists,
  incidents, broadcast listener, audit). Codex: don't edit those files on
  integration/raceday; merge this branch instead. Screens call the domain
  repositories in lib/core/backend_providers.dart directly (no new
  Firestore fallback), since the default backend is already Supabase.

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
