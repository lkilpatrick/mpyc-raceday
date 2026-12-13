# Cloudflare Worker trial

A trial of the "web on Cloudflare, Cloud Functions become Workers" part of
the Supabase + Cloudflare plan. One Worker (`mpyc-raceday-trial`) does both:

- **Static assets**: serves the Flutter web build (`../build/web`) from
  Cloudflare's edge, with SPA fallback to `index.html`. Only /, /index.html and /api/* run Worker code.
- **API routes** (`/api/*`, `src/index.js`):
  - `GET /api/health`: which Cloudflare location answered, plus the Supabase URL from config.
  - `GET /api/weather`: port of the NWS + NOAA CO-OPS part of the
    `refreshWeather` / `scheduledWeatherFetch` Cloud Functions. Cached at the
    edge for 60 s instead of a once-a-minute scheduler writing Firestore.

The web build uses Supabase for login and all data (Firebase is gone except
FCM push, sent from `src/push.js`). GET /api/health/supabase checks the
Auth settings endpoint using the public key. It does not test a user session.

## Run

```sh
cd cloudflare
npm install
CARTO_BASEMAPS_API_KEY=... npm run build:web   # same key as the CARTO_BASEMAPS_API_KEY GitHub secret;
                      # the CARTO key must allow mpyc-raceday.app and the trial host
npm test              # unit tests for the weather normalisation
node stage-assets.js  # exclude contact spreadsheets from the public site
npx wrangler dev      # http://localhost:8787
npx wrangler login    # once per machine (opens a browser)
npm run deploy   # https://mpyc-raceday.app
```

## MPYC mobile entry

The bare site shows the web login on desktop. On iOS and Android it shows
release status with a link to /?web=1. To enable each store redirect, set
IOS_APP_ID (numeric Apple ID) or ANDROID_PACKAGE_ID (published application ID)
in wrangler.jsonc and redeploy with the current web build. Leave unpublished
IDs blank. Query strings always open Flutter so Supabase callbacks stay local.

## Notes

- Only client-safe values (Supabase URL, publishable key) are in
  `wrangler.jsonc`. Secrets go in `npx wrangler secret put NAME` (deployed) or
  a git-ignored `.dev.vars` (local).
- Supabase Site URL is https://mpyc-raceday.app. Allow /?recovery=1 there
  and keep the trial workers.dev origin and its /?recovery=1 URL allowed.

## Separate club deployments

Give each club a new Supabase project. Apply the migrations to that project
after verifying its reference. Do not import the MPYC seed. Insert its own
club row with slug, name and short_name. In a private operator session insert
one row into private.raceday_deployment with club_id and first_admin_email.
Use a verified club administrator address. Enable email confirmation, set the
Auth site URL to the Worker origin, and allow the same origin with /?recovery=1.
Configure a mail provider for delivery to club members.

From cloudflare run `node club-build.js path/to/club.json`. Provide CLUB_SLUG,
CLUB_NAME, CLUB_SHORT_NAME, SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY and SITE_URL
(HTTPS origin without trailing slash). Optional CLUB_PRIMARY, CLUB_SECONDARY,
CLUB_ACCENT and CLUB_LOGO configure the login. Use only public client values.
Use the generated Wrangler config printed by the build for that Worker.
The standard npm deploy command remains specific to MPYC.

Additional clubs currently get signup, account access and administrator
approvals. Only `CLUB_SLUG=mpyc` builds open the full app
(`lib/features/auth/presentation/club_access.dart`). Account creation never imports Firebase passwords.

## Public race display and local simulator

From the cloudflare directory run `npm run simulate` with Node 22 or newer.
This starts an isolated preview on the Razer loopback interface. There is no
database setup for the demo. A prior Flutter web build is needed only for
the login page. The local control server stays outside the deployed static assets.
The hosted demo shares the fictional race engine from web/watch/race.mjs.

- http://127.0.0.1:8789/sim/ controls playback and individual devices.
- http://127.0.0.1:8789/watch/ opens the clubhouse screen.
- http://127.0.0.1:8789/watch/?screen=2 opens the second spectator.
- http://127.0.0.1:8789/ offers Watch race without signing in.

Playback opens mid-race at 10x. Restart begins with a five-minute sequence.
Public screens initially buffer for five race minutes (30 seconds at 10x).
The race clock measures time from the Class A gun. B starts three minutes
later. Show results jumps past the last delayed finish. Seek resets outages.
Turn off Loop to hold the final results. Stop the server with Ctrl+C.

Course 29 uses MY1, C to port and X from the MPYC seed. The shore is
schematic. Six software skipper trackers (four iOS, two Android) generate
synthetic GPS and tacks. Four crew log milestones. An iOS official runs the
start flags and an Android official records finishes. Two spectator clients
poll on different schedules. OS labels identify scenarios, not OS emulators.
These are line honors, without handicap scoring.

### Clubhouse demo

Use /watch/?demo=1 for the public, looping Course 29 display. It follows
the browser wall clock at 10x and renders five simulated minutes behind.
The cycle includes a prestart and two simulated minutes of final standings.
The demo never calls the real feed. /watch/ remains the opt-in real race.
Only the loopback simulator provides interactive playback and outage controls.

Fourteen Supabase Auth test accounts have admin-set app metadata
raceday_test_device (1 through 14) and raceday_test_role. Device order is
six skippers, four crew, start and finish RC, then two viewers. They receive
a simulation-only screen after login. A database trigger blocks club membership
and the approval queue excludes these identities. Use Auth admin tools to
rotate or disable them, never check credentials into Git. Device labels on
the fictional demo are public and do not authorize real operations.

### Real broadcast

Use the public_race migration and the Worker with the matching Flutter build.
Select a course before enabling Public broadcast in web event details.
An RC chair or web admin can stop it there. The event title and primary
course are public immediately. No raw keys, names of sailors or live feeds
are shared. Frames carry a rolling three-minute track history ending five
minutes ago, updated every ten seconds, with per-broadcast aliases. No
synthetic results appear on real broadcasts. Test with an isolated project
using supabase/tests/public_race_test.sql and actual GPS uploads before launch.
