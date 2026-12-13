# Push notifications setup (per club)

Remote push uses Firebase Cloud Messaging (FCM) on iOS and Android. The app
contains only `firebase_core` + `firebase_messaging`; nothing else from
Firebase. Each club's Cloudflare Worker sends; Supabase holds tokens and the
outbox. Design: [PUSH_NOTIFICATIONS_PLAN](PUSH_NOTIFICATIONS_PLAN.md).

MPYC builds default to the existing `mpyc-raceday` Firebase project (Android
and iOS apps for `org.sailsc.raceday`, APNs already configured), so they need
no Firebase dart-defines. Other clubs pass their own (step 4). Until the Worker
secrets are set, the cron returns `configured: false` and outbox rows wait as
`pending`.

## Pieces in the repo

| Piece | Where |
| --- | --- |
| Schema, triggers, Worker RPCs | `supabase/migrations/20261213040000_push_notifications.sql` |
| SQL tests | `supabase/tests/push_test.sql` (expect `PUSH TESTS: 21 passed, 0 failed`) |
| Sender, `/api/push/dispatch`, cron | `cloudflare/src/push.js`, `cloudflare/test/push.test.js` |
| App client | `lib/core/push/`, `lib/shared/widgets/push_listener.dart` |
| Native | `android/app/src/main/AndroidManifest.xml` (POST_NOTIFICATIONS, default channel), `ios/Runner/Runner.entitlements` (aps-environment), `ios/Runner/Info.plist` (remote-notification background mode) |

## One-time: RaceDay Firebase project (owner)

1. In the Firebase console, create or pick the project that will send push
   for all clubs. Only Cloud Messaging is used.
2. Add an Android app with package `org.sailsc.raceday` and an iOS app with
   bundle ID `org.sailsc.raceday`. Do not commit `google-services.json` or
   `GoogleService-Info.plist`; copy the values into the dart-define file below.
3. Apple Developer: enable Push Notifications on the App ID, create an APNs
   auth key (.p8), and upload it in Firebase > Project settings > Cloud
   Messaging > Apple app configuration (key ID + team ID). One key covers every
   app on that Apple team.
4. Google Cloud IAM: create a service account with only the role
   "Firebase Cloud Messaging API Admin" and download a JSON key. This key is a
   secret: it goes only into Worker secrets, never Git or chat.

## Per club

1. Supabase: apply the migration (`supabase db push`, or the SQL editor), then
   run `supabase/tests/push_test.sql` against a branch or test project.
2. Worker secrets (from `cloudflare/`, add `--config <club wrangler.json>` for
   club builds):
   ```sh
   npx wrangler secret put FCM_SERVICE_ACCOUNT_JSON   # paste the JSON key
   npx wrangler secret put SUPABASE_SERVICE_ROLE_KEY  # that club's service-role key
   npx wrangler secret put PUSH_DISPATCH_SECRET       # long random string
   ```
   Optional vars: `FCM_PROJECT_ID` (defaults to the key's project) and
   `PUSH_REMINDER_HOUR_UTC` (default 18). The cron (`* * * * *`) is in
   `wrangler.jsonc` and in club builds from `club-build.js`.
3. Instant delivery (optional; without it the cron delivers within a minute).
   In the Supabase SQL editor:
   ```sql
   select vault.create_secret('https://<club host>/api/push/dispatch', 'push_dispatch_url');
   select vault.create_secret('<same PUSH_DISPATCH_SECRET>', 'push_dispatch_secret');
   ```
   pg_net must be enabled (Database > Extensions).
4. Mobile build: put the Firebase values in a git-ignored define file, e.g.
   `push.<club>.json`, and add `--dart-define-from-file=push.<club>.json`:
   ```json
   {
     "FIREBASE_PROJECT_ID": "…",
     "FIREBASE_SENDER_ID": "…",
     "FIREBASE_ANDROID_APP_ID": "1:…:android:…",
     "FIREBASE_ANDROID_API_KEY": "AIza…",
     "FIREBASE_IOS_APP_ID": "1:…:ios:…",
     "FIREBASE_IOS_API_KEY": "AIza…",
     "FIREBASE_IOS_BUNDLE_ID": "org.sailsc.raceday"
   }
   ```
   These are client identifiers (they ship in every app), not secrets. A club
   with its own store listing registers its own bundle ID in step 2 above and
   uses its values here.

## Testing

- Android emulator: needs a Google Play system image
  (`google_apis_playstore`). Sign in, allow notifications, then insert a
  `fleet_broadcasts` row (or send one from RC) and watch the Worker logs.
- iOS Simulator on Apple silicon receives real remote push. Physical iPhones
  need device signing with the Push capability.
- Delivery results: `select * from public.push_outbox order by id desc limit 20;`
  (service role) or `rpc('push_outbox_summary', {p_club})` as a board member.

## Follow-ups

- FCM is moving from registration tokens to Firebase Installation IDs
  (`register()` / `onRegistered` in firebase_messaging 17). The app still uses
  `getToken()`, which FCM accepts during the migration. Switch the client and
  the Worker's message target together once FID sends are verified.
- Notification preferences screen (table `notification_preferences` is ready;
  kinds: broadcast, fleet_notification, course_selected, crew_assignment,
  duty_assignment, duty_reminder, crew_reminder, incident, hearing,
  maintenance, weather).
- Overdue water check-in alert to RC (needs an agreed "overdue" rule).
