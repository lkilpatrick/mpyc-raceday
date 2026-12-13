# RaceDay working agreement

Codex, Claude Code and Gemini (Antigravity) share this repository across the
Razer PC, the Mac and Claude cloud sessions. Antigravity commits are authored
"Luke Kilpatrick", so read commit messages and HANDOFF entries, not authors,
to tell who did what.
Treat "pick up where the other agent left off" as a request to resume the
latest relevant checkpoint. Chat history and local changes do not travel with Git.

## Start or resume

1. Check the checkout before changing anything. Run these from the repo root.

   ```sh
   git status --short --branch
   git worktree list
   git fetch origin
   git branch -vv
   git log --remotes=origin -10 --date=iso-strict --format="%h %ad %s %d" -- docs/HANDOFF.md
   gh pr list --json number,title,headRefName,baseRefName
   ```

2. Read the "Current state" section of [HANDOFF](docs/HANDOFF.md), then
   [HANDOFF](docs/HANDOFF.md) history as needed, [PROJECT_CONTEXT](docs/PROJECT_CONTEXT.md),
   [DECISIONS](docs/DECISIONS.md) and [ROADMAP](docs/ROADMAP.md). Check for a
   newer handoff on the requested task's branch. Use `git show HASH:docs/HANDOFF.md`
   and `git branch -r --contains HASH` with a hash from the log. Inspect commits
   since that checkpoint. If tasks overlap, coordinate ownership before editing.
   A newer timestamp on an unrelated task does not supersede this one.
3. Resume on the named working branch, or create a development branch for new
   work. Fast-forward only when safe. Preserve local edits and use a separate
   worktree if needed. Avoid rewriting shared history. If the branch predates
   these files, read them from `origin/main` with `git show`
   and bring the six files into the new working branch before checkpointing.
   Keep any newer instructions or handoff entries.

## While working and before stopping

- Keep one active writer per task branch. Use separate branches for parallel
  work. Review changes from the other machine before integrating them.
- Make small, logical commits. At each working milestone, run relevant checks,
  update the branch's handoff and push promptly. Do this again before stopping,
  even for unfinished work. Label incomplete checkpoints WIP. Do not rely on a
  final message arriving before a usage limit.
- Record consequential choices in DECISIONS and update ROADMAP and PROJECT_CONTEXT
  when scope or architecture changes. Reconcile the current handoff when merging
  branches. Preserve other active tasks.
- Review `git diff --cached` and stage only intended paths. Never commit private
  credentials, service account files, real member data or local environment files.
  The owner authorizes normal commits and pushes to development branches for
  assigned work. Use `git push -u origin HEAD` on a new branch and verify the
  remote tip matches HEAD. Report any unpushed work with machine and branch.
- Explicit owner approval is required to merge or push to main or deploy to
  production. Every push to `main` deploys production automatically through
  `.github/workflows/cloudflare-deploy.yml`. Production runs on Cloudflare
  Workers (`cloudflare/`) and Supabase (`supabase/`). Firebase is used only for
  Firebase Cloud Messaging push (`lib/core/push/`, `cloudflare/src/push.js`);
  Firestore, Firebase Auth, Functions and Hosting are gone. Keep live data
  intact. Use isolated test environments for migrations. Applying a Supabase
  migration to the live project also needs owner approval.

## Checks by scope

Follow the checked-out branch's CI (Flutter 3.38.5 is pinned; newer Flutter
cannot resolve the locked dependencies). Run `flutter pub get`, `flutter analyze`,
`flutter test` and the package tests in `.github/workflows/flutter-ci.yml`.
Build web with `flutter build web --release -t lib/main_web.dart`.
For Android use `flutter build apk --debug -t lib/main_mobile.dart` on Razer or Mac
(Mac emulator setup: see HANDOFF, AVD `RaceDay_Pixel_API36`).
For iOS use `flutter build ios --simulator -t lib/main_mobile.dart` (or target
a booted arm64 simulator UDID on Xcode 27+) on Mac.
Run `npm test` from `cloudflare/` and `node --test supabase/functions/tests/*.test.mjs`.
Record actual results and skipped checks.
