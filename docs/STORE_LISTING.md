# Store listing and submission checklist

Source of truth for the App Store Connect and Google Play Console listings of
MPYC Race Day (bundle / application ID `org.sailsc.raceday`). Keep it in step
with what is entered in the consoles. No credentials belong in this file.

## Identity

| Field | Value |
| --- | --- |
| App name (both stores) | MPYC Race Day |
| iOS subtitle (30) | Run and sail yacht club races |
| Play short description (80) | Race committee, skipper and crew tools for Monterey Peninsula Yacht Club racing. |
| Apple app ID | 6846843014 (SKU 001), team Pitter Patter Diving LLC `S3KNRH23V4` |
| Version | 1.0.0 (build 1) from `pubspec.yaml` |
| Primary / secondary category (iOS) | Sports / Navigation |
| Play category | Sports |
| Price | Free, no in-app purchases, no ads |
| Support URL | https://mpyc-raceday.app/docs/support.html |
| Privacy policy URL | https://mpyc-raceday.app/docs/privacy.html |
| Marketing URL | https://mpyc-raceday.app/docs/ |
| Copyright | 2026 Pitter Patter Diving LLC |
| Contact email (Play, public) | Luke to choose (see open items) |

## Description (both stores, under 4000 characters)

MPYC Race Day runs club sailboat racing at the Monterey Peninsula Yacht Club,
from the race committee boat to every skipper and crew on the water.

RACE COMMITTEE
- Pick the course from the club's course sheet with live wind and marks on the map
- Run the start sequence with a countdown that can sync to the starting horn
- Check boats in, record finishes, handle general recalls, postponements and abandonments
- Broadcast course postings and fleet messages to every boat's phone

SKIPPERS
- Check in for the day's race and record your GPS track while racing
- See the posted course, signals and countdown at a glance
- File protests and incident reports with time, place and photos
- Review results and replay your race afterwards

CREW
- Race timer, water check-in and quick access to the Racing Rules of Sailing
- Safety check-in so the race committee knows who is on the water

SPECTATORS AND MEMBERS
- Follow races on a delayed live map and watch replays of past races
- Weather from the club station and NOAA, including wind, tide and forecast

Accounts are for club members. After you sign up, a club administrator approves
your account and assigns your roles. You can delete your account at any time in
More > Profile.

## Keywords (iOS, 100 characters, comma separated, no spaces)

sailing,regatta,yacht club,race committee,sailboat,racing,start timer,protest,GPS track,MPYC

## Promotional text (iOS, 170, editable any time)

Race day for the Monterey Peninsula Yacht Club: courses, start sequence, check-ins, GPS tracks, protests and results in one app.

## What's New (1.0)

First release.

## Age rating

- Apple: 4+ (all content questions None/No; Shared Location = Yes because boat
  positions are shared with the race committee and, delayed and anonymized, on the
  public race viewer). Messaging and Chat = No (crew chat is off in 1.0). Saved in
  App Store Connect 2026-12-13.
- Google (IARC): answer No to violence, sexuality, language, controlled
  substances, gambling; Yes to "shares user's physical location with other users";
  No to user-to-user chat; no purchases. Expected rating Everyone / PEGI 3.

## App Review notes (iOS) and app access (Play)

> MPYC Race Day is a club-members app for the Monterey Peninsula Yacht Club.
> New sign-ups must be approved by a club administrator before the race tools
> open, so please use the demo account below, which is already approved with
> Skipper and Race Committee roles.
>
> Sign in: enter the demo email in "Email or Signal Number" and the password.
> Try: Race Committee mode > set up a race > start sequence; Skipper mode >
> check in; More > Profile > Delete Account (please do not run the delete on the
> demo account, or tell us so we can recreate it).
>
> Location is used to check in and record your boat track during an active
> race; background location runs only while a race is active. The microphone is
> used only to detect the starting horn's loudness on the device; nothing is
> recorded. No audio, location or personal data is sold or used for tracking.

The demo account credentials are typed into the console by Luke (or filled from
his password manager); they are never stored in the repo.

## Crew chat is off in 1.0

The per-boat crew chat (`crew_chat_screen.dart`) has no Report or Block action,
which App Store Guideline 1.2 expects for user-to-user messaging. Nothing in the
app linked to it, and 1.0 removes its `/crew-chat` route and the "crew chat"
wording, so age ratings answer Messaging and Chat = No. Add Report/Block before
turning it back on.

## Demo reviewer account

`appreview@mpyc-raceday.app` in the live MPYC Supabase project, created
2026-12-13 with roles member, crew, skipper and rc_chair and a placeholder boat
"Review Boat" (sail 0000). The password is only in Luke's macOS Keychain item
"MPYC RaceDay App Review demo account" and in the two consoles. Remove the user
after review if it is no longer needed.

## Apple App Privacy (nutrition label)

Data used to track you: none. Data linked to the user (all for App Functionality,
none for advertising or third-party marketing):

| Category | Type | Linked | Tracking | Purpose |
| --- | --- | --- | --- | --- |
| Contact Info | Name | Yes | No | App Functionality |
| Contact Info | Email Address | Yes | No | App Functionality |
| Contact Info | Phone Number (optional emergency contact) | Yes | No | App Functionality |
| Location | Precise Location | Yes | No | App Functionality |
| User Content | Photos or Videos | Yes | No | App Functionality |
| User Content | Other User Content (incident reports, protests) | Yes | No | App Functionality |
| Identifiers | User ID | Yes | No | App Functionality |
| Identifiers | Device ID (push token) | Yes | No | App Functionality |

Not collected: health, financial, contacts, browsing/search history, purchases,
audio data (the horn detector measures sound level on device only), diagnostics,
usage data.

## Google Play Data safety

- Data collected: Location (approximate, precise); Personal info (name, email,
  phone number); Photos; Other user-generated content; App info and performance:
  none; Device or other IDs (FCM token).
- Purpose for all: App functionality (and Account management for name/email).
- Shared with third parties: No (Supabase, Cloudflare and Firebase act as
  service providers, which Play does not count as sharing).
- Encrypted in transit: Yes. Users can request deletion: Yes (in-app, and the
  privacy page URL above). Collection required: Location and personal info are
  required for the app's core function; photos are optional.
- Account deletion URL: https://mpyc-raceday.app/docs/privacy.html#account-deletion
  (in-app path: More > Profile > Delete Account).

## Play declarations

- Foreground service: type `location` (FOREGROUND_SERVICE_LOCATION). Use: race
  track recording continues while the screen is off during an active race the user
  started. Play asks for a short video showing the user starting a race check-in
  and the ongoing notification; record it on the emulator or a phone.
- Background location: not requested (no ACCESS_BACKGROUND_LOCATION); tracking
  runs as a foreground service.
- Ads: No. Target audience: 18 and over (club members; not designed for children).
- News app: No. Government app: No. Financial features: None. Health: None.

## Screenshots

Generated from simulators at store sizes into
`~/Developer/personal/mpyc-raceday-builds/screenshots/` (not committed):

- iPhone 6.3" (1206x2622, `raw/`): App Store Connect now takes this as the primary
  iPhone size. Five uploaded to the 1.0 version on 2026-12-13. `ios-6.9/` holds
  1320x2868 copies if a 6.9" set is wanted.
- Play phone (1080x2160, `play-phone/`), feature graphic and 512 icon in
  `~/Developer/personal/mpyc-raceday-builds/store-assets/`.
- iPad 13" (2064x2752): required only if the app supports iPad (it does: the
  Runner target is universal), unless the device family is set to iPhone only.
- Play phone: 1080x1920 or larger, 2 to 8 images. Feature graphic 1024x500 required.
- Play icon 512x512 (from `assets/images/burgee.png`).

## Build artifacts

- Android: `flutter build appbundle --release -t lib/main_mobile.dart --dart-define-from-file=.env`
  signs with the upload key named in `android/key.properties` (git-ignored). The
  upload keystore lives at `~/Developer/personal/mpyc-raceday-signing/` with its
  password in the macOS Keychain item "MPYC RaceDay Android upload keystore".
  Play App Signing holds the app signing key.
- iOS: `flutter build ipa --release -t lib/main_mobile.dart --dart-define-from-file=.env`
  then upload `build/ios/ipa/*.ipa` with Transporter or
  `xcrun altool --upload-app`, or open `build/ios/archive/Runner.xcarchive` in
  Xcode Organizer and Distribute App > App Store Connect.
