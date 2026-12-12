# RaceDay handoff · 2026-12-12

**Codex · Razer PC · `docs/agent-handoff` · Documentation ready for review**

The shared protocol is in [AGENTS.md](../AGENTS.md). This branch starts at
`main` commit `8c8c289`. No feature branches were merged. No deployment or
database change was made. The next proposed engineering task is to integrate
the existing migration work in a fresh worktree.

## Resume from either machine

From any checkout, including an older Mac branch, run the following.

```sh
git status -sb
git fetch origin
git show origin/docs/agent-handoff:AGENTS.md
git log --remotes=origin -10 --format="%h %s %d" -- docs/HANDOFF.md
```

Read the latest relevant handoff using `git show HASH:docs/HANDOFF.md`.
If this is still the latest checkpoint and integration is the assigned task,
start from the docs branch in a clean worktree so the instructions travel with it.

```sh
git worktree add --no-track -b integration/raceday ../mpyc-raceday-integration origin/docs/agent-handoff
```

Check for an existing integration branch first. Resume it if present.
Refresh the PRs below before merging anything. #22 already includes the
listed #21 head. Compare new commits before assuming that remains true.

## GitHub snapshot · all five PRs open

| PR | Branch | Head | Base | Scope |
| --- | --- | --- | --- | --- |
| [#21](https://github.com/lkilpatrick/mpyc-raceday/pull/21) | `claude/project-thread-rdgny5` | `c0ab40c` | main | Flutter architecture, race engine, UI and mode gating |
| [#22](https://github.com/lkilpatrick/mpyc-raceday/pull/22) | `claude/project-thread-pdaw3c` | `297f98d` | #21 | Supabase schema, repositories, viewer delay, RC timing and race flow |
| [#2](https://github.com/lkilpatrick/mpyc-raceday/pull/2) | `claude/project-thread-p7tbod` | `7b22db3` | main | Roles, web fixes, Android identity and signing |
| [#23](https://github.com/lkilpatrick/mpyc-raceday/pull/23) | `claude/ios-setup-and-fixes` | `4b892a1` | main | iOS build setup and shared simulator fixes |
| [#24](https://github.com/lkilpatrick/mpyc-raceday/pull/24) | `claude/project-thread-hnvh09` | `4086470` | main | Cloudflare web hosting and weather trial |

## Evidence and outstanding checks

- A pairwise Git merge preview of #22 with #23 found conflicts in
  `analysis_options.yaml`, `lib/features/app_mode/presentation/mobile/rc_home_screen.dart`
  and `lib/features/rc_race/presentation/mobile/steps/rc_setup_step.dart`.
  #22 with #2 and #22 with #24 each merged cleanly in preview. A combined
  build still needs testing.
- Both Worker weather tests passed at `4086470`. Flutter builds, Android,
  iOS and live Supabase state were not verified during this handoff.
- Razer has local uncommitted cache header edits in `firebase.json`.
  They are absent from GitHub. Compare them with #2 before reconciling.
  Do not overwrite them. Check the Mac separately for unpushed work.

## Template for the next checkpoint

Replace the current snapshot as work progresses. Keep unresolved items.

- Date and time with zone, agent, machine, working branch, PR and last code SHA
- Goal, completed work, in-progress files and pending decisions
- Checks run, results, skipped checks and machine-specific follow-up
- Blockers, local-only changes and whether the code was pushed
- Exact next action, target branch and any approvals still needed
