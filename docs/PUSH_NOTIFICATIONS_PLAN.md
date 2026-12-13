# Push notifications plan (iOS + Android)

Status: proposal, awaiting owner decisions (2026-12-13). Full doc:
https://claude.ai/artifact/B7sgi8xCG4mc8uRfXvf3mD

## Recommendation

FCM for both platforms (Option A). The app adds back only `firebase_core` and
`firebase_messaging` (no Auth, Firestore or Functions). Each club's Cloudflare
Worker sends with the FCM HTTP v1 API, signing a service-account JWT with
WebCrypto. Supabase stays the record for tokens and outgoing messages.

Alternatives: B = FCM on Android + direct APNs on iOS (+3-4 h, APNs needs
HTTP/2 from Workers, unverified); C = OneSignal (third-party processor, still
needs FCM/APNs credentials per club).

## Flow

1. App gets FCM token after sign-in and upserts `push_tokens`
   (existing table, owner-only RLS); deletes it on sign-out; `route` in the data
   payload drives go_router on tap; foreground uses flutter_local_notifications.
2. Triggers on source tables insert into new `push_outbox` (club_id, kind,
   title, body, route, audience).
3. Supabase Database Webhook calls Worker `POST /api/push/dispatch`
   (shared secret); Worker cron each minute retries and runs scheduled sends.
4. Worker resolves audience with the service-role key, honours
   `notifications_enabled` and new `notification_preferences`, sends via FCM v1,
   deletes `UNREGISTERED` tokens, records results.

Worker secrets: `FCM_SERVICE_ACCOUNT_JSON`, `SUPABASE_SERVICE_ROLE_KEY`,
`PUSH_DISPATCH_SECRET`.

## Triggers

Ported from removed Cloud Functions: fleet broadcasts, fleet notifications,
course selected, crew notices, crew/duty reminders (cron), incident reported,
hearing scheduled, maintenance assigned. New: weather alerts, overdue water
check-in alert to RC on duty.

## White-label

One RaceDay-owned Firebase project; one Android + iOS app registration per
club bundle ID (none needed for clubs inside `org.sailsc.raceday`). APNs .p8
key per Apple team. Per-club Worker secrets and webhook; Firebase app values
passed via club-config dart-defines, not committed files.

## Estimate

About 14-16 agent hours (6-8 h wall clock with two agents) plus ~1 h owner
console setup. Option B adds 3-4 h.

## Open decisions

- Accept firebase_messaging back for push only (A) vs B.
- Shared RaceDay Firebase project vs per club.
- Reuse the Google Cloud project hosting Maps keys vs a new one.
- Confirm trigger list.
