# December 2026 web demo

The seed creates three completed races on December 2, 5 and 9 and four
scheduled races on December 13, 16, 20 and 27. Each completed race has
two fleet starts, four boat check-ins and four scored finishes. All four
boats have positions every 20 seconds along Course 29 (MY1, C, X). Other
fixtures include four fictional roster members and boats, RC duty,
four checklist templates, three signed-off checklists, four maintenance
requests, three resolved incidents, and four broadcasts and weather
observations per past race.

## Public archive

[Past race replays](https://mpyc-raceday.app/watch/?replays=1) on MPYC
contains the three fictional replays as static files. Guests can select
a season and race, play, scrub, or step by 20 seconds. The looping demo
has its own link on the same page. The deployment fixtures contain only
the three completed demo races and their course and boat data.

To publish a recorded race, open its event details after finalizing it
and choose **Public replay** as an RC chair or web administrator. The
archive retains a snapshot of the course marks and anonymous boat
tracks. It lists races by their season, or by year if unassigned. The
same control removes a replay. Reopening or cancelling the race also
withdraws it from the archive. The live viewer still uses its separate
five-minute-delayed feed.

## Start an isolated Supabase stack on Windows

Run these commands in PowerShell from the repository root with Docker
running. They use a separate local project directory.

```powershell
$demoRoot = 'C:/developer/raceday-december-local'
New-Item -ItemType Directory -Path $demoRoot -Force | Out-Null
npx --yes supabase init --workdir $demoRoot
Copy-Item supabase/migrations "$demoRoot/supabase" -Recurse -Force
Copy-Item supabase/seed/mpyc_courses.sql "$demoRoot/supabase/seed.sql" -Force
npx --yes supabase start --workdir $demoRoot -x studio,imgproxy,edge-runtime,logflare,vector,supavisor,postgres-meta
$db = 'supabase_db_raceday-december-local'
docker cp supabase/seed/december_demo.sql "${db}:/tmp/december_demo.sql"
docker exec $db psql -U postgres -d postgres -v ON_ERROR_STOP=1 -c "set raceday.local_demo='on'" -f /tmp/december_demo.sql
```

Rerunning the seed keeps the same fixture IDs. Create a confirmed user
in local Supabase Auth, then run the SQL below on the same local
database with the returned user UUID in place of `DEMO_USER_UUID`.

```sql
begin;
insert into private.raceday_deployment(club_id)
  select id from public.clubs where slug='mpyc'
  on conflict(singleton) do nothing;
insert into public.club_memberships(club_id,user_id,roles)
  select id,'DEMO_USER_UUID','{web_admin}' from public.clubs where slug='mpyc';
insert into public.members(club_id,user_id,first_name,last_name,notifications_enabled)
  select id,'DEMO_USER_UUID','December','Admin',false from public.clubs where slug='mpyc';
commit;
```

Run `npx --yes supabase status --workdir $demoRoot` for the local API URL
and publishable key. Put them in `web-defines.json` outside the checkout
as `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY`. Set `SITE_URL` to
`http://127.0.0.1:8175`. Loopback HTTP is available in development builds.

```powershell
flutter build web --profile --no-web-resources-cdn --pwa-strategy=none -t lib/main_web.dart --dart-define-from-file="$demoRoot/web-defines.json"
python -m http.server 8175 --bind 127.0.0.1 --directory build/web
```

Sign in at [Local web app](http://127.0.0.1:8175/). In Season Calendar,
navigate to December 2026. In Race Events, enable **Show past events**
to see completed races. Open a completed race and select **Race Replay**.
Use the two 20-second buttons to step through the positions, or play and
scrub the timeline. On mobile, open **Results ? Past Races** or
expand a completed race in the skipper's Results tab. The original Razer
demo login is stored in `C:/developer/raceday-december-local/demo-login.json`.

The local stack serves stored weather observations through Supabase.
The live weather page requires the Worker weather endpoint.
