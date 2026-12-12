# Cloudflare Worker trial

A trial of the "web on Cloudflare, Cloud Functions become Workers" part of
the Supabase + Cloudflare plan. One Worker (`mpyc-raceday-trial`) does both:

- **Static assets**: serves the Flutter web build (`../build/web`) from
  Cloudflare's edge, with SPA fallback to `index.html`. Static requests never
  run Worker code, so they are free and don't count against request limits.
- **API routes** (`/api/*`, `src/index.js`):
  - `GET /api/health`: which Cloudflare location answered, plus the Supabase URL from config.
  - `GET /api/weather`: port of the NWS + NOAA CO-OPS part of the
    `refreshWeather` / `scheduledWeatherFetch` Cloud Functions. Cached at the
    edge for 60 s instead of a once-a-minute scheduler writing Firestore.

The web app itself is unchanged and still talks to Firebase; this trial is
only about hosting and the Worker runtime.

## Run

```sh
cd cloudflare
npm install
npm run build:web     # flutter build web into ../build/web
npm test              # unit tests for the weather normalisation
npx wrangler dev      # http://localhost:8787
npx wrangler login    # once per machine (opens a browser)
npx wrangler deploy   # https://mpyc-raceday-trial.<account>.workers.dev
```

Remove it with `npx wrangler delete mpyc-raceday-trial`.

## Notes

- Only client-safe values (Supabase URL, publishable key) are in
  `wrangler.jsonc`. Secrets go in `npx wrangler secret put NAME` (deployed) or
  a git-ignored `.dev.vars` (local).
- Firebase Auth may need the `*.workers.dev` hostname added under Authorized
  domains for sign-in flows that redirect or pop up.
