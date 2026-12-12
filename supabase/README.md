# Supabase backend (Postgres)

RaceDay is moving off Firebase onto Postgres behind the Supabase API stack
(PostgREST, Auth, Realtime, Storage). Everything the database needs lives
here as plain SQL, so the same schema runs on Supabase cloud or on
self-hosted Supabase pointed at any Postgres.

Project: `gcwmbckpxspesswvxmeh` (https://gcwmbckpxspesswvxmeh.supabase.co).

## Layout

| Path | What |
|---|---|
| `migrations/` | Schema, RLS policies, functions. File names match the versions recorded in the project, so `supabase db push` treats them as applied. |
| `tests/rls_test.sql` | Role-by-role access tests. Builds fixtures, impersonates each role, and always rolls back. Ends with `RLS TESTS: N passed, 0 failed`. |
| `seed/mpyc_courses.sql` | MPYC club row + course data (marks, distances, wind groups, fleets, courses). Generated, idempotent. |

## Model in one paragraph

Every table has `club_id`. A user belongs to clubs through
`club_memberships(club_id, user_id, roles[])`, which is the only place
roles live (`web_admin`, `club_board`, `rc_chair`, `skipper`, `crew`), and
only a club's web admin can change it. RLS policies call helpers in the
`private` schema (`is_club_member`, `has_role`, `is_rc`, `is_board`, ...)
that mirror the old `firestore.rules` helpers. `members` is the club roster
(from Clubspot); a member row links to a login through `user_id`, and a
trigger stops members editing anything but their own profile fields.
Integration secrets (Clubspot API key, Twilio) are stored in Supabase Vault
via `set_club_integration_secret()` and are readable only by the service
role (Edge Functions). The anonymous role has no table access.

Firestore to Postgres, the main renames: `crewSlots[]` on an event became
`event_crew_slots`; `crew_assignments` became `boat_crew_assignments`;
`incidents` + `race_incidents` merged; `crew_profiles` + `skipper_profiles`
became `user_profiles`; `live_tracks/*/boats/*/points` became
`track_points` + `live_positions`; `crew_chats/*/messages` became
`chat_messages`; `settings/*` became `club_settings` (non-secret) and
`club_integrations` (secret); `weather_logs` + `weather_entries` merged;
`finish_records.letterScore` became `score_code` (same values as
`ScoreCode` in `packages/raceday_domain`).

## Common tasks

```bash
# Re-generate the course seed after editing assets/courses_seed.json
python3 scripts/supabase/generate_course_seed.py

# Apply / test against a database (DB password lives in your git-ignored .env)
psql "$SUPABASE_DB_URL" -f supabase/seed/mpyc_courses.sql
psql "$SUPABASE_DB_URL" -f supabase/tests/rls_test.sql   # expect: RLS TESTS: N passed, 0 failed

# Make yourself web admin of MPYC after signing up (run as the DB owner)
insert into public.club_memberships (club_id, user_id, roles)
select c.id, u.id, '{web_admin}' from public.clubs c, auth.users u
where c.slug = 'mpyc' and u.email = '<your email>'
on conflict (club_id, user_id) do update set roles = excluded.roles;
```

New schema changes: add a migration file here, apply it (Supabase CLI
`supabase db push`, or the MCP connector), then rename the file to the
version the project records.

## Who sees what on race day (migration `viewer_mode`)

| Person | Positions while the race runs (start_pending, running) | Writes |
| --- | --- | --- |
| Race committee: rc_chair, web_admin, or a non-declined RC duty slot on the event | Live (tables and the private Broadcast channel `race:<event>:positions`) | Starts, finishes, check-ins, event status for that event |
| Skipper or crew racing in the event (checked-in boat, or crew assignment) | None, except their own rows (RRS 41, outside help) | Own track and check-in |
| Everyone else in the club (race viewer, no roles needed) | `delayed_positions(event)`: each boat's latest point at least the viewer delay old | None (own profile and push token only) |

Outside that window every member sees full tracks. The delay is per club:
`club_settings` key `viewing` = `{"delay_seconds": 300, "open_join": true}`.
Anyone signed in can join a club as a viewer with `join_club_as_viewer(slug)`
unless `open_join` is false. Tests: `supabase/tests/viewer_mode_test.sql`.

The Broadcast channel is private. Turn off "Allow public access" in the
project's Realtime settings so nobody can open a public channel with the
same name.
