# Go-live checklist: first real race

Status as of 2026-12-13. Owner is who has to act. "Agent" means Claude, Codex
or Antigravity can do it once Luke says go. Work top to bottom: the first
section blocks a real race, the second should be done before it, the third
can follow.

## 1. Must do before the first real race

| # | Item | Owner | How / where |
|---|------|-------|-------------|
| 1 | **Clear test data** from live Supabase: the `Demo Race Day` event and its demo boats' tracks, the `DEMO-*` boats, demo protests and maintenance (`supabase/seed/clear_demo_ops.sql`), and revoke the six Role Test accounts' grants (one is an extra Web Admin). Keep the App Review account (`appreview@mpyc-raceday.app`). | Luke approves, agent runs | One SQL script against live, after a final export. Audit log will record every delete. |
| 2 | **Email round trip.** Custom SMTP is already live: Resend, sender `team@mpyc-raceday.app` ("Race Day Admin"), domain verified through Cloudflare DNS. Not yet checked end to end: sign up with a fresh address and do one password reset, on a phone. | Luke or agent (5 minutes) | Any new email address; check spam on first send. |
| 3 | **Load the real roster and boats.** Enter the live Clubspot API key and club ID in System Settings → Integrations, run a roster preview, then import. Add the club's real racing boats (sail numbers, classes, PHRF) and approve skipper/RC accounts. | Luke | [CLUBSPOT](CLUBSPOT.md). Without Clubspot, add boats on the web Fleet page. |
| 4 | **Race committee roles.** Give the PRO and RC volunteers `rc_chair` (and a second `web_admin` besides Luke) so race day does not depend on one login. | Luke | Web → Members. Role changes now appear in the audit log. |
| 5 | **Courses and marks check.** Confirm mark positions and the course list against the current sailing instructions; set the start/finish line. | Luke / PRO | Web → Courses. |
| 6 | **On-water rehearsal.** One practice start on the water with the RC iPhone: horn detection, start sequence, background GPS from two or three boats, finishes, abandon/postpone, then finalize. Use a test event, not the demo one, and delete it after. | Luke + one skipper | iPhone release build (see [IOS_DEVICE_TESTING](IOS_DEVICE_TESTING.md)). |
| 7 | **Race broadcast check.** Watch `/watch/` on a second device during the rehearsal (five-minute public delay) and confirm the RC controls and handset uploads reach `/api/race`. | Agent during the rehearsal | HANDOFF open item 8. |
| 8 | **App builds in hands.** RC and skippers need the app: TestFlight for iPhone (needs Xcode signed in with the Apple Distribution cert), Play internal testing for Android. The web app at https://mpyc-raceday.app works as a fallback for everyone. | Luke | App Store Connect app 6846843014; Play app 4972861208077927520. Remaining Play items: content rating, sign-in details, target audience. |

## 2. Should do before the first real race

| # | Item | Owner | How / where |
|---|------|-------|-------------|
| 9 | **Club weather station.** The MPYC Ambient station cannot be read: its public dashboard no longer serves readings, so the app falls back to KMRY (airport, 2.7 mi inland). Create an **Application Key** and an **API Key** at ambientweather.net → Account → API Keys, then `cd cloudflare && npx wrangler secret put AMBIENT_APP_KEY` and `npx wrangler secret put AMBIENT_API_KEY`. No redeploy needed. | Luke (keys), agent can set them | Weather history logs the club station automatically once the keys work. |
| 10 | **Maintenance schedule.** Web → Maintenance → Schedule → **Add from Templates** for Duncan's Watch, Signal/Mark/Safety boats and Race Equipment (17 standard tasks: engine, safety gear, VHF, flags, horns, marks, haul-out...). Set the real "last done" dates by marking items complete. | Luke / fleet captain | Templates in `lib/features/maintenance/domain/maintenance_templates.dart`. |
| 11 | **Protest workflow walkthrough.** Open the demo protests (Web → Incidents) to see each state: filed, hearing scheduled, redress decided, complaint resolved. Agree who on the jury uses the app, then clear the demo rows (item 1). | Luke + PRO | Seed: `supabase/seed/golive_demo_ops.sql`. |
| 12 | **Instant push.** Optional Vault secrets `push_dispatch_url` / `push_dispatch_secret` so race notices go out immediately instead of within a minute. | Agent | [PUSH_SETUP](PUSH_SETUP.md). |
| 13 | **Audit log review.** System Settings → Audit Log now shows every change to races, starts, finishes, check-ins, protests, maintenance, boats, courses, members, roles and settings (database triggers, source `db`). Check it after the rehearsal. | Luke | Migration `20261213233000_audit_triggers_demo_flags`. |

## 3. After the first race

- Score export to Clubspot (Clubspot Ready flag on finalize) and results posting.
- `getToken` deprecation in `lib/core/push/push_service.dart` (firebase_messaging 17). Still works; moving to Firebase Installation IDs also changes the Worker's send target, so do it with a real-device push test, not before the first race.
- QA follow-ups from PR #28 (offline flag after hot restart; "Race 1 of 3" counting postponed starts).
- Re-enable crew chat once report/block is built (hidden for 1.0, App Store guideline 1.2).

## Race-day morning (each event)

1. Check the weather page: primary station reading is fresh and history is logging.
2. RC opens the event, picks the course, opens check-in.
3. Confirm the safety boat and mark boat have no open **critical** maintenance requests.
4. After racing: finalize, review protests filed within the time limit, mark the event Clubspot Ready.
