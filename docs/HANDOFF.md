# RaceDay handoff · 2026-12-12

**Codex | Razer PC | `integration/raceday` | 2026-12-12 13:30 PST**

- WIP deployment. Supabase signup and role migration applied to the existing
  project. Confirmation and reset URLs point to the MPYC Worker. Verified
  first admin claim pending, address stored privately in the database.
- Anonymous and pending accounts have no club membership. SQL signup tests,
  31 access tests and 10 viewer tests passed with rolled-back fixtures.
- Supabase login on web and mobile is the default. Flutter tests passed (343).
  Recheck web recovery changes and deploy the new Worker bundle.
  Firebase-backed data screens still need migration. Firebase logins are
  available only in an explicit legacy MPYC build.
- Keep the original checkout's firebase.json changes. Do not merge main.
- Earlier deployment baseline follows.

- Deployed [RaceDay](https://mpyc-raceday-trial.luke-5a1.workers.dev)
  on the existing trial Worker, version `cab59c51-9ce8-40c1-ac22-fde76f305014`.
  Root, JS, health, Supabase Auth probe and weather returned HTTP 200.
  Browser automation was unavailable. Login and authenticated flows remain untested.
- Linked Supabase project `gcwmbckpxspesswvxmeh` had MPYC and 57 courses,
  with no users or memberships. Applied only the missing split-write migration,
  sequenced after viewer mode. Rollback tests reported 31 RLS and 10 viewer passes.
- Web compiled with BACKEND=supabase for migrated features. Web sign-in
  and much of the app still depend on Firebase. No DNS or main changes.
- RC home and timing now share today's session, and the map watches the event.
  Flutter analysis clean, 338 default app tests, 3 Supabase-mode widget
  tests and 2 Worker weather tests passed. Android was last built at the
  previous integration baseline. Rebuild after the RC changes.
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
