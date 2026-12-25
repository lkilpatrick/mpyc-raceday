# RaceDay decision log

## Public season replay archive

Keep the three fictional December tracks as MPYC Worker assets.
On live data, RC chairs and web admins explicitly publish finalized
events. Store a separate snapshot, with per-race boat aliases and
20-second positions confined to the race window. Remove the snapshot
on unpublication or reopening. Public catalog reads require no
session. Keep the live broadcast and its delay independent.

## Active membership and role changes

A suspended roster record retains roles for an administrator to restore by
reactivating it. Unlinking or deleting it removes the club grant. An RC duty
slot can only add event privileges for a current member. All client role
changes use assign_club_roles so approval checks and revocation apply equally.
Only Web Admin, RC Chair and Club Board can open listed web dashboard routes.
Live role test users are real grants and must stay separate from simulator
identities. Keep credentials outside Git.

## Clubspot directory import

Keep email login independent from the upstream roster. The existing Supabase
Vault setup lets an Edge Function fetch a complete roster without copying
server credentials to Cloudflare. Require a web admin, a manual preview
and a matching digest on confirmation. Never infer privileges from tags.
Keep exceptions private. No login creation, role changes, automatic removal
or Clubspot writes during import. Link unique eligible verified matches
when approved. Clubspot identity federation and boats are separate work.

## Course 29 demo and test roles

The owner selected unique passwords for 14 restricted live Auth users.
Server-managed device metadata maps these users to simulation roles only.
Reject real memberships for these users and exclude them from club approvals.
The anonymous demo is a separate mode with a synthetic clock. It never loads
real tracking data or publishes real positions. Interactive controls stay local.

## Public race display

A public spectator has no membership or direct GPS table access. An RC chair or
web admin must start the broadcast for an event. The database exposes only the
published event title, course, club short name and delayed anonymous tracks.
Both GPS time and server receipt must be at least five minutes old, even after
racing. Re-enabling starts a new window and rotates boat aliases. Only one event
per club may be on air. A broadcast expires after 12 hours. Local simulation
uses the same display with a separate virtual clock and fictional data.

## 2026-12-12 Supabase screens, storage, weather, email

Screens call the backend-neutral domain repositories directly; no new
Firestore fallbacks. Files live in private Supabase Storage buckets
(photos, attachments) under the club id and are shown through signed
URLs. Live station weather comes from the club Worker's /api/weather,
polled by the app, instead of a scheduler writing rows. Integration
secrets go to Vault and are never read back. Auth email uses Resend SMTP
on the club domain, one sender per club deployment.

## 2026-12-12 Member approval

Verified signup stays pending. Preselect Member for new approvals only.
Member alone gets mobile viewer mode, without Crew or dashboard privileges.
Existing roles stay intact. For future Clubspot seeding, key roster rows by
club and clubspot_id. Require approval of verified matches before granting
Member. Never infer elevated roles from roster fields or email alone.

## 2026-12-12 MPYC web entry

Keep both MPYC hosts on the same Worker. Use mpyc-raceday.app as the
Supabase Site URL and return PKCE links to the requesting MPYC origin.
Route bare mobile visits by platform only. Leave redirects disabled until
each listing is public. Disable Flutter offline caching on this build so
return visits reach the Worker.


## 2026-12-12 · Shared development process · Owner approved

Use GitHub checkpoints for Codex and Claude Code across Razer and Mac.
Keep one shared instruction file and import it from CLAUDE.md. Each task branch
carries its own handoff so independent work can proceed without overwriting a
single central file. Discover checkpoints across branches with the log command
in [AGENTS.md](../AGENTS.md). Switching agents is manual. Only pushed work is
available on the other machine.

Development branch commits and pushes are authorized. Main changes and
production deployment require explicit approval because every push to main
deploys the production Worker (updated 2026-12-13; main used to deploy Firebase).

## 2026-12-12 · Platform direction · Owner selected

Move web hosting and server workloads toward Cloudflare and identity, database,
realtime and storage toward Supabase. Keep Flutter shared across platforms.
Validate mobile changes on Android on Razer and iOS on Mac.

## 2026-12-12 · Incremental migration · Implemented in PR #22

Repository interfaces and a build flag allow race workflows to move in stages
while other features still use Firebase. Test both paths before changing the
default. The bootstrap comment anticipates retaining Firebase Cloud Messaging.
The final push provider and production cutover are still open decisions.
Superseded 2026-12-13: Firebase removed except FCM (see Push notifications below).

For new entries include date, status, decision, rationale, consequences and
the relevant PR or commit. Mark superseded decisions and link replacements.

## 2026-12-12 ? Unreleased deployment

Use the existing trial Worker and linked RaceDay Supabase project. Keep the
original Firebase site and main branch unchanged. The unapplied policy split
now runs after viewer mode because viewer mode alters the original policy names.
Keep contact spreadsheets out of the Worker asset upload.

## 2026-12-12 - Club identity and approval

Each club has a dedicated Supabase project and Worker. Use Supabase email
signup and require verified email plus admin-assigned roles. No open viewer
enrollment. The first administrator is designated by an operator in the
private deployment table and can claim access once. Never put the address
or admin keys into a client bundle. A Firebase UID is not a Supabase UUID.

## 2026-12-13 · Firebase removed except push · Implemented on main

Status: implemented. Firestore, Firebase Auth, Functions, Hosting, rules and
native Google services config were removed and `integration/raceday` merged to
`main` (owner-approved). Production is the Cloudflare Worker plus Supabase.
PRs #2, #21, #23 and #24 were closed as superseded.

## 2026-12-13 · Push notifications via FCM and the club Worker · PR #25

Status: implemented and deployed; end-to-end device test pending. Owner chose
Option A: Firebase Cloud Messaging for iOS and Android, sent by each club's
Worker through FCM HTTP v1 with a service account. Supabase triggers queue
`push_outbox`; the Worker drains it on a one-minute cron or an instant pg_net
ping. Consequence: `firebase_core` and `firebase_messaging` stay in the app and
each club needs a Firebase project, APNs key and Worker secrets. See
[plan](PUSH_NOTIFICATIONS_PLAN.md) and [setup](PUSH_SETUP.md).

## 2026-12-16 · Offline finishes and tracks are kept on the phone

Status: merged in PR #45. Finishes get a
client-generated UUID and go to a SharedPreferences outbox when a save fails
for lack of signal, so a resend is an idempotent upsert. A save the server
refuses (Postgres or PostgREST error) is not queued; the RC is told to put
that boat on paper. Unsent track points and the race summary are also kept
in SharedPreferences and resent on launch, reconnect and resume. Finalizing
results waits until no finishes are waiting, so a queued boat is never scored
DNF. Consequence: queued data lives on one phone until it sends.

## 2026-12-24 · Google Analytics on the docs site only

Status: merged in PR #47. The
docs site (`site/`, served at `/docs/`) loads GA4 measurement ID
G-Z80TDK5XGK from `site/src/layout.html`, with Google signals and ad
personalization off. Custom events in `site/src/site.js` record only which
link or page was used, never typed input. The Flutter app, the web dashboard,
the mobile entry page and `/watch/` are not tagged. The privacy page says so.
Consequence: the website now sets analytics cookies; no CSP change was needed
because neither the Worker nor the static assets send a CSP header today.

## 2026-12-24 · Keep assigned finishes until the server confirms them

Implemented on `codex/raceday-reliability`. This updates the December 16
offline decision. Save the assigned result locally before the first network
attempt. Keep a refusal separate from automatic retries so its timestamp
survives a restart, even if no scoring screen was open. The committee can
retry the original ID or explicitly discard the local copy. Unassigned
crossing times remain in the Scoring screen until matched to a boat.

Review checks a fresh race, roster of check-ins and finish sheet before
confirmation and again before writing. Batch any confirmed DNFs together.
The final event update is still a separate request. This reduces conflicts
between phones but does not provide a database transaction across devices.

## 2026-12-24 · Recover queued GPS tracks under the original skipper

Implemented on `codex/raceday-reliability`. The server attributes GPS points
to the current login. Check the original club and skipper on each background
batch and summary. When reopening the race, let any batch already in flight
finish before loading the remaining points. Preserve refused batches and
summaries for a manual retry from Skipper Home. Show a successful upload only
after delivery. No new database schema or provider is required.
