# raceday_ui

The RaceDay design system, shared by the mobile and web apps.

- `ClubBranding`: a club's name and brand colours. One instance per club; the app picks it from club settings.
- `RaceDayColors`: semantic colour tokens as a `ThemeExtension` (brand, status, race signal flags, neutrals). Read them with `context.raceColors`.
- `buildRaceDayTheme`: builds the light, dark and dense (web) themes from a `ClubBranding`.

Screens should use `context.raceColors.<token>` or `Theme.of(context).colorScheme` instead of `Colors.*` or hex values, so a club's branding applies everywhere.
