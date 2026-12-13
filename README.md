# RaceDay

<p align="center">
  <img src="assets/images/burgee.png" alt="Club Burgee" width="140" />
</p>

<h3 align="center">The complete digital race management platform for<br/><strong>Yacht Clubs &amp; Sailing Fleets</strong></h3>

<p align="center">
  <em>From the starting horn to the final score — every aspect of race day, in the palm of your hand.</em>
</p>

---

> **Using the app?** See the [user guide](docs/user/README.md) for race committee, skippers, crew, viewers and club admins.

## What Is RaceDay?

RaceDay is a **purpose-built, real-time race management system** that transforms how yacht clubs run sailboat racing. It replaces clipboards, paper sign-ins, VHF confusion, and post-race spreadsheets with a single, beautiful platform that connects everyone — from the Race Committee on the water to skippers at the helm, crew on the rail, and spectators on the dock.

**One app. Every role. Every race.**

- **Race Committee** gets a digital command center — course selection with live wind data, automated start sequences with horn detection, one-tap finish recording, and instant score publishing to Clubspot.
- **Skippers** get GPS-tracked race mode, remote check-in with souls on board, a synced countdown timer, one-tap protest filing with automatic weather and GPS capture, and a virtual protest flag.
- **Crew** get a role-specific dashboard, safety and MOB procedures, synced race timer, and post-race sign-off.
- **Onshore spectators** get a live leaderboard with corrected times updating in real time, a notice board, weather hub, and access to GPS race replays.

The **web dashboard** gives RC Chairs, Club Board members, and Admins full control over the season — calendar management, crew assignments, course configuration, fleet management, incident review, maintenance tracking, weather analytics, and Clubspot integration.

### By the Numbers

| | |
|---|---|
| **57** courses across 6 wind groups | **13** race marks mapped and diagrammed |
| **4** fleet classes (Santana 22, Shields, PHRF A, PHRF B) | **5** user roles with granular access |
| **4** mobile modes (RC, Skipper, Crew, Onshore) | **11+** weather stations (NOAA, CO-OPS, WU, Ambient) |
| **Real-time** Supabase sync across all devices | **1-minute** weather updates from NOAA |

---

## Mobile App — 4 Modes, 1 App

The mobile app adapts its entire interface based on your role. Switch modes anytime from the mode bar at the top of every screen.

### Race Committee Mode

Everything the RC needs to run a race from the committee boat.

- **Guided Race Flow (Stepper)** — A 6-step guided workflow: Setup → Check-In → Start → Running → Scoring → Review. Each step has a dedicated UI with status tracking and state machine transitions.
- **Multi-Fleet Course Selection & Broadcast** — Assign separate courses to up to 4 fleets. Choose from 57 courses filtered by live wind direction. One tap broadcasts all fleet course assignments via push notification. Per-fleet course dropdowns with fleet renaming and VHF channel broadcast.
- **Start Sequence & Horn Detection** — Automated countdown with flag state tracking. Microphone-based horn detection to sync timing automatically. "Advance to Next Signal" button to skip the timer forward to the next signal point (4:00 prep, 1:00 prep down, 0:00 start).
- **Shorten Course & Abandon Race** — Solid, high-contrast teal and red buttons on the start sequence screen. Sends fleet-wide broadcasts automatically.
- **Finish Line Recording** — Big, tactile "FINISH" button. Each tap locks in a boat's crossing time with sail number entry. Supports OCS, DNS, DNF, DSQ, and RET letter scores with undo.
- **Live Race Map** — Real-time boat positions on a map during the race with boat count badge and abandon/scoring actions.
- **Race Check-In Management** — See which boats have checked in (including remote GPS check-ins from skippers), souls on board counts, and boats still missing.
- **Scoring & Results** — View corrected times (PHRF), publish results, and push scores to Clubspot.
- **Race History** — Browse finalized and abandoned race sessions with review and export status.
- **Fleet Broadcast** — Send course changes, postponements, or general recalls to the fleet instantly.
- **Incident Management** — Review and manage on-water incidents and protests filed by skippers and crew.
- **Live Weather** — Wind speed, direction, gusts, temperature, humidity, and barometric pressure from multiple stations.

### Skipper Mode

Streamlined race-day workflow for the person in charge of the boat.

- **Persistent Weather Header** — Wind direction (° + compass), speed (kts), gust, temperature, and data freshness visible on every skipper screen. Taps through to full weather detail.
- **Smart Home Screen** — Active race status card with contextual actions (Check In / View Race / View Results), quick-action buttons (Protest, Results, Rules), and recent results preview.
- **Check-In with GPS Auto-Start** — Check in to the active race session. GPS tracking starts automatically upon check-in and writes your initial position to the live positions feed.
- **Race Mode (RC-Synced Timer)** — Timer starts automatically when RC marks the race as running — no manual sync needed. Shows elapsed time from the official start timestamp, not device time. Stats: speed, max speed, distance (NM), track points.
- **GPS Tracking** — High-accuracy position stream (5m distance filter) publishing to `live_positions` every 5 seconds during the race, 15 seconds pre-start. Wakelock keeps the screen on.
- **Finish Zone Detection** — When within the configurable finish zone radius, the Finish Race button becomes prominent. Finish stops tracking and updates check-in status. Track upload to `race_tracks` with full metadata.
- **DNF / Withdraw** — One-tap retire with confirmation. Marks DNF, stops tracking immediately.
- **Auto-Stop on Abandon** — If RC abandons the race, tracking stops automatically.
- **Incident / Protest Filing** — Type selector (Protest / Incident / Note), auto-captures GPS position, weather snapshot, current race event, and time. Location on course picker, other boat sail numbers, description. Sends to RC for review.
- **Results Review** — Browse recent race results with expandable finish tables. Your boat highlighted with "(You)" label. Shows position, elapsed time, and letter score.
- **Racing Rules Reference** — Quick reference: Part 2 basics, mark-room, starting, penalties, protests, and club notes.

### Crew Mode

Ultra-minimal, distraction-free interface for everyone on the boat who isn't the skipper.

- **Crew Profile** — Set your name, select your boat, and choose your position from 15 options: Tactician, Navigator, Main trimmer, Jib/Genoa trimmer, Spinnaker trimmer, Spinnaker hoist/douse, Pit, Mast, Bow, Helm (non-skipper), Rail/ballast, Floater, Grinder, Watch/lookout, or Spectator (on boat). Saved to `crew_profiles` and attached to incident reports.
- **Persistent Weather Header** — Same compact weather bar as Skipper mode — wind arrow, speed, gust, direction, temp, freshness — visible on every crew screen.
- **Huge Race Timer** — Dominant 80pt monospace timer bound to the official RC start time. Shows correct elapsed time even if the app is opened mid-race. States: "No active race", pre-start status (Setting up / Check-in open / Start pending), live count-up with green "RACING" badge, "Race Abandoned" (red), "Race Complete" (green).
- **Incident / Protest Filing** — Same form as Skipper but tagged with crew role, position, and boat. Auto-captures GPS, weather, race event, and time. Submissions clearly marked as coming from crew.
- **Racing Rules Reference** — Full rules quick reference accessible from the bottom nav.
- **Locked-Down Navigation** — Only 3 tabs: Home, Rules, More. No chat, no map, no leaderboard, no check-in, no scoring, no checklists, no maintenance.

### Onshore / Spectator Mode

Follow the racing from the dock, the clubhouse, or anywhere — no login required for read-only data.

- **Live Weather Card** — Wind speed/direction with compass arrow, gust, temperature, humidity, station name, and freshness indicator ("2m ago" / orange "Stale" badge). Taps through to full weather detail.
- **Next Event Card** — Upcoming race from `race_events` with name, date ("Today" highlight), status badge mapped to all race session states (setup → finalized/abandoned), course info, and a live race elapsed clock when running.
- **Live Leaderboard Card** — Streams `finish_records` ordered by position. Shows top 8 finishes with position, sail number, boat name, elapsed time, and trophy icons for podium. "LIVE" badge when race is active. Falls back to "No active race" / "Race In Progress" / "No results" empty states.
- **Live Race Map Card** — Real-time boat positions from `live_positions` on a Flutter Map. Stale detection (>60s = grey marker + age label), speed display, RC vs boat color coding. Course marks from `marks` collection. Live boat count badge.
- **Mode-Aware Race Banner** — When a race is active, a green "RACE IN PROGRESS" banner appears with a "Watch Live" button (instead of the RC's red Timing/Check-In banner).
- **Weather Hub** — Full weather station feed from the club's location — wind, temperature, humidity, pressure.

### Shared Features (All Modes)

- **Mode Switcher** — Tap the mode indicator bar at the top of any screen to switch between RC, Skipper, Crew, and Onshore modes. Mode persists to the member profile in Supabase. Each mode has fully isolated bottom nav routes to prevent shell/standalone route conflicts.
- **Racing Rules Reference** — Complete Racing Rules of Sailing database with search, quick reference chips, browse by Part/Section, bookmarks, recent lookups, and adjustable text size.
- **Situation Advisor** — Step-by-step guide through crossing, overtaking, mark rounding, start line, tacking/gybing, and obstruction encounters with applicable rules and explanations.
- **Profile** — View your roles, member number, membership status, emergency contact, notification preferences, and Clubspot member portal link.
- **Home Screen** (RC/Onshore) — Current weather with wind arrow, your boat info with photo upload, today's race status, upcoming races, last 2 race results, and maintenance alerts.

---

## Web Dashboard

The command center for race management, accessible to RC Chairs, Club Board, and Admins.

### Admin Dashboard
- **At-a-Glance Metrics** — Next race countdown, open maintenance requests, season progress, active member count.
- **Live Wind Widget** — Embedded real-time wind display from NOAA station data.
- **Upcoming Events** — Next 5 race events with status and crew fill indicators.
- **Activity Feed** — Recent actions across the platform (check-ins, incidents, maintenance, crew changes).
- **Attention Needed** — Critical maintenance items, events needing crew, and unresolved incidents.

### Season Calendar & Events
- **Full Race Calendar** — Visual calendar with all race events, color-coded by series.
- **CSV Import** — Bulk import race schedules from spreadsheet.
- **Series Management** — Create and manage race series (Spring, Summer, Fall, etc.).
- **Event Detail** — Per-event management: crew assignment, course selection, check-in status, weather history, timing, and results.

### Crew Management
- **Crew Assignment** — Drag-and-drop crew assignment to race committee roles.
- **Availability Tracking** — Members can indicate availability for upcoming events.
- **Role-Based Assignment** — Assign specific RC roles (PRO, Timer, Pin Boat, etc.).
- **CSV Download** — Export crew rosters.

### Course Configuration
- **57 Courses** across 6 wind groups with color coding (S/SW red, W blue, NW green, N amber, Inflatable purple, Long teal).
- **Course Builder (List-Reorder UI)** — Build courses mark-by-mark inside the Edit Course modal. Add marks from a catalog, reorder via Move Up/Down buttons, set Port (red) / Starboard (green) rounding per leg, choose finish type (Committee Boat or Club Mark). Two-column layout with live preview panel.
- **Live Course Diagram** — Read-only map preview updates in real time as marks are added, removed, or reordered. Polyline with labeled mark pins, Start (S) and Finish (F) indicators.
- **Auto Distance Calculation** — Total distance in nautical miles computed automatically via haversine great-circle formula. Updates on every sequence change. "Auto" badge on the distance field.
- **Structured Course Data** — Courses stored as ordered `CourseLeg[]` with `markId`, `rounding`, and `order`. Legacy description string (`START - Xp - 1s - FINISH`) auto-generated on save for backward compatibility.
- **Interactive Course Diagrams** — North-up orientation, mark-type icons (permanent, government, harbor, inflatable), leg arrows, START/FINISH rectangles.
- **13 Race Marks** — Full mark management with codes, types, and coordinates.
- **Distance Matrix** — 56 mark-to-mark distances for course length calculation.
- **Wind-Based Recommendations** — Courses automatically recommended based on current wind direction.
- **Seed Data** — One-click seeding of all course data from JSON.

### Fleet & Boat Management
- **Master Fleet List** — All registered boats with sail number, name, owner, class, PHRF rating.
- **Class Filtering** — Filter by Santana 22, Shields, PHRF A, PHRF B, RC Fleet.
- **RC Fleet Flag** — Mark boats as Race Committee fleet vessels.
- **CSV Import** — Bulk import fleet data.
- **Boat Profiles** — Individual boat records with race history and GPS tracks.

### Checklists
- **Template Builder** — Create checklist templates with sections and items.
- **Completion Tracking** — Real-time progress as crew complete checklists on mobile.
- **Compliance Dashboard** — See which checklists are complete, in progress, or overdue.
- **History** — Full audit trail of all checklist completions.

### Incidents & Protests
- **Incident Review** — All reported incidents with status workflow (Reported → Protest Filed → Hearing Scheduled → Hearing Complete → Resolved).
- **Smart Create Dialog** — Event picker, course picker with dynamic mark-based locations, boat picker from fleet, weather auto-populate.
- **Protest Form Generator** — US Sailing Hearing Request Form generation with pre-filled data from the situation advisor.
- **Weather Snapshot** — Automatic capture of wind, temperature, humidity, and pressure at time of incident.
- **GPS Location** — Incidents filed from mobile include the skipper's GPS position.

### Maintenance
- **Request Management** — Track maintenance requests with priority (Critical, High, Medium, Low) and status (Open, In Progress, Complete).
- **Photo Attachments** — Visual documentation of issues.
- **Scheduled Maintenance** — Recurring maintenance task management.
- **Critical Alerts** — Critical items surface on the dashboard and mobile home screen.

### Fleet Broadcasts & Notifications
- **SMS Notifications** — Course selection, fleet broadcasts, and urgent notices via SMS.
- **Email Notifications** — Crew assignments, reminders, maintenance updates, incident notifications, weekly summaries.
- **Push Notifications (FCM)** — Real-time push to all mobile devices.
- **Targeted Broadcasts** — Send to specific fleets, all racers, or the entire club.

### Weather System
- **Multi-Source Weather** — Configurable per club in Admin Settings: AmbientWeather (club station), NOAA NWS/METAR airports, NOAA CO-OPS tide gauges, and Weather Underground PWS stations.
- **1-Minute Updates** — the Worker `/api/weather` route serves data cached for 60 seconds.
- **Per-Event Weather Logs** — Historical weather data tied to each race event.
- **Station Map** — All weather stations plotted on an interactive map.
- **Fallback Logic** — If the primary station goes stale, the system automatically falls back to the best available source.

### Reports & Analytics
- **Season Summaries** — Participation stats, race counts, series standings.
- **Member Activity** — Track engagement across the season.
- **Weather Analytics** — Wind patterns and conditions across race days.

### Member Management
- **Clubspot Sync** — Daily automatic sync of member data from Clubspot API (names, contact info, membership status, tags).
- **Role Assignment** — Assign web_admin, club_board, rc_chair, skipper, or crew roles.
- **Member Portal** — Direct link to each member's Clubspot portal.
- **Score Push** — Push finish times to Clubspot for official scoring.

---

## Role-Based Access

| Role | Mobile | Web | Description |
|------|--------|-----|-------------|
| **web_admin** | All modes | Full access | System administrator — inherits all roles |
| **club_board** | All modes | Dashboard, Reports, Members | Club governance and oversight |
| **rc_chair** | RC + Skipper modes | Dashboard, Calendar, Crew, Courses, Checklists, Incidents, Fleet, Broadcasts | Race operations lead |
| **skipper** | Skipper + Crew modes | — | Boat captain — race features, maintenance reporting |
| **crew** | Crew + Onshore modes | — | Crew member — basic mobile access |

---

## Architecture

```
┌──────────────────────────────────────────────────────────────┐
│                       Flutter App                             │
│  ┌─────────────┐  ┌─────────────┐  ┌──────────────────────┐  │
│  │   Mobile     │  │    Web      │  │    Shared Layer      │  │
│  │  4 Modes     │  │  Dashboard  │  │  Models / Repos /    │  │
│  │  Adaptive UI │  │  11+ Pages  │  │  Providers / Services│  │
│  └─────────────┘  └─────────────┘  └──────────────────────┘  │
│         Riverpod 3.x State Management                         │
│         GoRouter Navigation (mobile shell + web shell)        │
└────────────────────────┬─────────────────────────────────────┘
                         │
              ┌──────────▼──────────┐        ┌──────────────────────────┐
              │  Supabase (per club) │        │ Cloudflare Worker (per   │
              │  Auth (email)        │        │ club): web assets,       │
              │  Postgres + RLS      │◄──────►│ /api/weather, /api/race, │
              │  Realtime, Storage   │        │ /api/push/dispatch, cron │
              │  Edge: clubspot-     │        └────────────┬─────────────┘
              │  roster              │                     │ FCM HTTP v1
              └─────────────────────┘          ┌──────────▼──────────┐
                                               │ Firebase Cloud       │
                                               │ Messaging (push only)│
                                               └─────────────────────┘
```

### Tech Stack

- **Flutter 3.38.5** (CI pin) — Dart, Material 3, single codebase for Android, iOS, and Web
- **Supabase** — Auth, Postgres with row-level security, Realtime, Storage (`supabase/`)
- **Cloudflare Workers** — hosts the web build and server routes, deployed from `main` (`cloudflare/`)
- **Firebase Cloud Messaging** — push notifications only (`lib/core/push/`, `cloudflare/src/push.js`)
- **Riverpod 3.x** — reactive state management
- **GoRouter** — declarative routing with separate web and mobile shells
- **Geolocator** — high-accuracy GPS tracking for race mode and check-ins
- **NOAA / CO-OPS / AmbientWeather** — weather via the Worker `/api/weather`
- **Clubspot API** — roster staging via the `clubspot-roster` Edge Function
- **Wakelock Plus** — keeps screen on during race timing and GPS tracking

---

## Getting Started

Agents: read [AGENTS.md](AGENTS.md) and [docs/HANDOFF.md](docs/HANDOFF.md) first.

### Prerequisites
- Flutter SDK 3.38.5 exactly (newer stable cannot resolve the locked dependencies; on the Mac use `mise exec flutter@3.38.5 --`)
- Node.js 22 (Worker and tests)
- Wrangler (via `npm install` in `cloudflare/`) for local Worker runs

### Setup

```bash
flutter pub get
cp .env.example .env    # public client values only; see comments in the file
```

### Environment

`.env` holds compile-time client values (`SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY`, `CLUB_SLUG`, `CARTO_BASEMAPS_API_KEY`, …) passed with `--dart-define-from-file=.env`. Everything in it ships in the client bundle, so never put server secrets there. Server secrets (Supabase service-role key, FCM service account, push dispatch secret, Ambient weather keys) are Worker secrets set with `wrangler secret put`; the Clubspot key lives in Supabase Vault via System Settings.

### Run Locally

```bash
flutter run -d chrome -t lib/main_web.dart --dart-define-from-file=.env
flutter run -d <device-id> -t lib/main_mobile.dart --dart-define-from-file=.env
```

Local runs talk to the configured Supabase project (production for MPYC). The public race simulator runs fully offline: `cd cloudflare && npm run simulate`, then open http://127.0.0.1:8789/sim/.

### Tests

```bash
flutter analyze && flutter test
(cd packages/raceday_domain && dart test)   # see .github/workflows/flutter-ci.yml for all packages
(cd cloudflare && npm test)
node --test supabase/functions/tests/*.test.mjs
```

### Deploy

Pushing to `main` deploys production through `.github/workflows/cloudflare-deploy.yml` and requires owner approval. Supabase migrations in `supabase/migrations` are applied to the live project separately, also with owner approval. Per-club deployment: [cloudflare/README.md](cloudflare/README.md).

---

## Project Structure

```
lib/
├── core/                       # Theme, error handling, constants
├── features/
│   ├── admin/                  # Web dashboard, member management, system settings
│   ├── app_mode/               # Mobile mode system (RC, Skipper, Crew, Onshore)
│   │   ├── data/               #   AppMode enum, provider, profile persistence
│   │   └── presentation/       #   Mode switcher, RC timing, spectator (4 live cards),
│   │       └── mobile/         #   leaderboard, mode nav config
│   ├── skipper/                # Skipper mode: home, check-in, race, results, incidents
│   │   └── presentation/       #   WeatherHeader widget, 5 screens
│   ├── crew/                   # Crew mode: home (timer), profile, incidents
│   │   └── presentation/       #   3 screens, ultra-minimal nav
│   ├── rc_race/                # Guided RC race flow: 6-step stepper + history
│   │   ├── data/               #   RaceSession model with status state machine
│   │   └── presentation/       #   Setup, Check-in, Start, Running, Scoring, Review steps
│   ├── auth/                   # Login, verification, roles, member model, profile
│   ├── boat_checkin/           # Fleet management, event check-ins (RC + skipper)
│   ├── checklists/             # Templates, active completion, history, compliance
│   ├── courses/                # 57 courses, 13 marks, diagrams, wind groups, selection
│   ├── crew_assignment/        # Calendar, availability, event detail, CSV export
│   ├── home/                   # Home screen (weather, boat, races), more screen
│   ├── incidents/              # Incident reporting, protest workflow, form generator
│   ├── maintenance/            # Request management, scheduling, photo attachments
│   ├── race_mode/              # Legacy GPS track recording (used by skipper race screen)
│   ├── racing_rules/           # RRS database, search, situation advisor, protest filing
│   ├── reporting/              # Combined protest + maintenance mobile reporting
│   ├── reports/                # Season reports and analytics (web)
│   ├── timing/                 # Start sequence, finish recording, results, scoring
│   └── weather/                # Multi-source weather, live providers, history, map
├── mobile/                     # Mobile shell (mode-aware), router, bottom nav
├── shared/                     # Shared models, services, widgets, web utils
├── web/                        # Web shell, router, sidebar, scaffold
├── bootstrap.dart
├── main_web.dart
└── main_mobile.dart

packages/                       # raceday_domain, raceday_backend_supabase, raceday_ui
cloudflare/                     # Worker (web hosting, API routes, push, cron)
supabase/                       # Migrations, SQL tests, Edge Functions
scripts/                        # Course seed generator and distance recalculation
assets/
├── courses_seed.json           # 57 courses, 13 marks, 56 distances, 6 wind groups, 4 fleets
├── racing_rules.json           # Complete Racing Rules of Sailing reference
└── images/                     # Burgee, club assets
```

---

## Server Code

| Component | Where | Description |
|-----------|-------|-------------|
| `/api/weather` | `cloudflare/src/weather.js` | NWS + NOAA CO-OPS (+ Ambient when keys are set), edge-cached 60 s |
| `/api/race` | `cloudflare/src/index.js` | Delayed public race feed for `/watch/` |
| `/api/push/dispatch` + cron | `cloudflare/src/push.js` | Drains Supabase `push_outbox` and sends via FCM |
| `clubspot-roster` | `supabase/functions/clubspot-roster` | Stages Clubspot members for admin approval |

---

## Data Flow

### Weather (Multi-Source)
```
NOAA / CO-OPS / Ambient → Worker /api/weather (edge cache 60 s) → app polls → UI
```

### Race Mode GPS Tracking
```
Phone GPS (high accuracy, 5m filter) → TrackPoint list → "Finish" → Upload to Supabase race_tracks
                                                                      ↓
                                                          Tagged with: event, course, date,
                                                          boat name, sail #, class, stats
```

### Protest Filing (from Situation Advisor)
```
Encounter type → Sub-questions → Applicable rules → "File Protest"
                                                      ↓
                                          Auto-captures: GPS position, weather snapshot,
                                          today's event + course, timestamp
                                                      ↓
                                          Creates incident in Supabase with status: protestFiled
```

### Notifications
```
App action → Postgres trigger → push_outbox → Worker (cron or pg_net ping) → FCM → device
```

### Clubspot Integration
```
Clubspot API → clubspot-roster Edge Function → staged roster → admin approval → memberships
(Score push and member-portal sessions are not ported yet.)
```

---

## Scripts

| Script | Description |
|--------|-------------|
| `scripts/supabase/generate_course_seed.py` | Generates the Supabase course seed from `assets/courses_seed.json` |
| `scripts/recalc_distances.js` | Recalculates course leg distances |

---

## What's Next

- **Background GPS Tracking** — Foreground service for continuous position publishing even when the app is backgrounded
- **Offline Position Queue** — Queue GPS updates locally when offline and flush when reconnected
- **Finish Line Geofence** — Line-segment finish detection (two coordinates) instead of radius-based zone
- **Course Builder v2** — Drag-and-drop reorder, rounding arrows on map preview, duplicate leg action, keyboard shortcuts
- **US Sailing / PHRF Certificate Sync** — Pull handicap ratings and certifications automatically
- **Race Replay Viewer** — Animated playback of GPS tracks on the course diagram
- **Crew Weight Tracker** — Class compliance weight tracking for one-design fleets
- **Photo Attachments on Incidents** — Allow photo upload with protest/incident submissions

---

## License

Private — RaceDay Yacht Club Platform. See [docs/NEW_CLUB_ONBOARDING.md](docs/NEW_CLUB_ONBOARDING.md) to configure and deploy for a new yacht club.
