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

The web build enables Supabase for migrated repositories. Supabase handles login.
Unmigrated data screens still use Firebase. GET /api/health/supabase checks the
Auth settings endpoint using the public key. It does not test a user session.

## Run

```sh
cd cloudflare
npm install
CARTO_BASEMAPS_API_KEY=... npm run build:web   # same key as the Firebase deploy secret;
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
approvals. Legacy MPYC screens remain isolated until their data dependencies
are migrated. Account creation never imports Firebase passwords.
