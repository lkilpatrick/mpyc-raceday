# RaceDay handoff · 2026-12-12

**Codex | Razer PC | `integration/raceday` | Razer checks passed | 2026-12-12T12:55-08:00**

All five PR heads below are integrated at `a3652b2`. #22 includes #21.
Resolved lint exclusions, the RC event subscription and live/manual wind UI.
Flutter 3.38.5 resolved the workspace lockfile. Worker tests passed (2/2)
and Functions syntax passed. Flutter app tests passed (336), as did the domain (32),
UI (5) and Supabase mapper (8) tests. Removed generated UI test artifacts
from version control. Flutter analysis passed after the import-only fix
at `7adb4bd`. Release web and debug Android builds passed using the
default Firebase backend. APK package verified as `org.sailsc.raceday`.
Gradle reported deprecation and Java 8 warnings. No device, live service,
Supabase end-to-end or iOS tests were run.
No deployment or production data change. The original Razer checkout retains
its local cache edits. Do not overwrite them.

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
Next for migration, reconcile RC event selection with the backend flag
before staging checks. See [project context](PROJECT_CONTEXT.md).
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
