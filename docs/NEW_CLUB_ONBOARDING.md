# Onboarding a New Yacht Club to RaceDay

RaceDay is built to run from a single codebase for any yacht club. Each club gets an isolated Supabase project, a Cloudflare Worker + custom domain, and its own branding, weather stations, map area, marks, courses, and season calendar.

## 1. Provision Supabase

1. Create a new Supabase project in the club's region.
2. Push all SQL migrations from `supabase/migrations/`:
   ```sh
   supabase link --project-ref <club-project-ref>
   supabase db push
   ```
3. Insert the club's row in `public.clubs` (do **not** run MPYC's seed data):
   ```sql
   insert into public.clubs (slug, name, short_name, timezone)
   values ('scyc', 'Santa Cruz Yacht Club', 'SCYC', 'America/Los_Angeles');
   ```
4. Configure Auth → URL Configuration:
   - **Site URL:** `https://<club-domain>`
   - **Redirect URLs:** `https://<club-domain>/?recovery=1`, `https://<club-domain>/?web=1`
5. Have the first administrator sign up via the web app, then grant `web_admin` in `public.club_memberships` for that `club_id` and `user_id`.

## 2. Configure Club Settings (Admin → System Settings)

Sign in as the new `web_admin` and open **System Settings**:

1. **Race tab → Club Identity & Race Area Map Defaults**
   - Set **Club Full Name** and **Club Short Name** (overrides displayed titles across web and mobile).
   - Set **Center Latitude**, **Center Longitude**, and **Default Zoom** for the club's racing waters.
   - Set Handicap System (`PHRF`, `IRC`, `ORC`, `One Design`), Timing Precision, and Start Sequence length.
2. **Weather tab → Weather Stations**
   - Enter the club's local station IDs:
     - **Ambient Weather Dashboard ID** & display name (optional primary club station)
     - **NWS / Airport Station IDs** (comma-separated ICAO codes, e.g. `KWVI, KSJC`)
     - **NOAA CO-OPS Tide Station ID** (e.g. `9413745`)
     - **Weather Underground Station IDs** (comma-separated PWS IDs)
   - *(Alternatively, pass `WEATHER_STATIONS_JSON` as a Cloudflare Worker var.)*
3. **Clubspot tab (optional)**
   - Enter the club's Clubspot Club ID and API key (stored in Supabase Vault, never in client builds).

## 3. Load Marks, Courses & Season Calendar

1. **Courses → Manage → Marks:** Add permanent/temporary GPS marks for the racing area.
2. **Courses → Manage → Courses:** Create the club's courses (map auto-centers on the marks' centroid).
3. **Season Calendar → Import Calendar:** Upload a `.csv` with `Title`, `Start Date`, `Start Time`, and optional `Description`, `Location`, `Contact`, `Extra Info`, `RC Fleet`, `Race Committee` columns.

## 4. Build & Deploy the Club's Cloudflare Worker

Create a `club.json` file (never commit it to Git):

```json
{
  "CLUB_SLUG": "scyc",
  "CLUB_NAME": "Santa Cruz Yacht Club",
  "CLUB_SHORT_NAME": "SCYC",
  "SITE_URL": "https://raceday.exampleclub.org",
  "SUPABASE_URL": "https://<club-project-ref>.supabase.co",
  "SUPABASE_PUBLISHABLE_KEY": "<club-publishable-key>",
  "CLUB_PRIMARY": "#1B3A5C",
  "CLUB_SECONDARY": "#CF4520",
  "CLUB_ACCENT": "#C9A94E"
}
```

Build and deploy from `cloudflare/`:

```sh
cd cloudflare
node club-build.js /path/to/club.json
# Review the generated wrangler.json, then deploy:
npx wrangler deploy --config <printed-wrangler-config-path>
```

Set Worker secrets on the new Worker (`SUPABASE_SERVICE_ROLE_KEY` so the Worker can read `club_settings.weather` and dispatch push notifications, plus `FCM_*` / `PUSH_DISPATCH_SECRET` if enabling mobile push — see [PUSH_SETUP.md](PUSH_SETUP.md)).

## 5. Mobile App (Optional)

- To ship a club-branded mobile build, supply the same `--dart-define-from-file=club.json` (plus `FIREBASE_*` defines) when running `flutter build apk` / `flutter build ipa`, and replace `assets/images/burgee.png` with the club's burgee before regenerating icons via `dart run flutter_launcher_icons`.
