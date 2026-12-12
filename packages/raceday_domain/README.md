# raceday_domain

Pure Dart domain layer shared by the RaceDay mobile and web apps.

Rules:
- No imports of Flutter, Firebase, Supabase or any other backend package.
- Models are plain Dart (`DateTime`, not backend timestamp types).
- Repository interfaces live here; implementations live in the app or a backend package.
- Race logic (start sequence, scoring) lives here so it can be unit tested without widgets.

Run tests with `dart test` from this folder.
