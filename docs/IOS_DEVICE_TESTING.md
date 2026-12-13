# Installing RaceDay on an iPhone

The Runner target already signs with team Pitter Patter Diving LLC
(`S3KNRH23V4`), bundle ID `org.sailsc.raceday`, automatic signing and the
Push Notifications entitlement (`aps-environment` development). The App ID
with Push is registered in the Apple Developer account. What is missing on
the Mac is an Apple ID in Xcode and a development certificate, and the
phone has to be registered. Only the account holder can do those steps.

## One-time setup (owner, about 10 minutes)

1. **Sign in to Xcode.** Xcode → Settings → Accounts → `+` → Apple ID. Use
   the Apple ID that is Account Holder of Pitter Patter Diving LLC. Select
   the team and click **Manage Certificates… → `+` → Apple Development**.
   `security find-identity -v -p codesigning` should then list one
   "Apple Development" identity.
2. **Connect the iPhone** by cable (first time) and tap **Trust** on the
   phone.
3. **Turn on Developer Mode** on the phone: Settings → Privacy & Security →
   Developer Mode → On, then restart the phone and confirm.
4. **Register the phone.** Open `ios/Runner.xcworkspace` in Xcode, choose
   the phone as the run destination, select the Runner target → Signing &
   Capabilities. With "Automatically manage signing" on, Xcode registers
   the device and makes a development profile. Any red error there names
   what is missing.

## Install a build

From the repo root (Flutter 3.38.5 via mise):

```sh
xcrun devicectl list devices            # note the iPhone's identifier
mise exec flutter@3.38.5 -- flutter run --release \
  -d <iphone-id> -t lib/main_mobile.dart --dart-define-from-file=.env
```

`--release` installs an app that keeps working after the cable is
unplugged. Use `--debug` for hot reload while plugged in (a debug build
only launches from Xcode or `flutter run` on iOS 14+).

The first launch may say "Untrusted Developer": Settings → General → VPN &
Device Management → the developer certificate → Trust.

If the install fails with "integrity could not be verified" and
`0xe8008014 (The executable contains an invalid signature)` on
`Flutter.framework`, the build reused output from an earlier
`flutter build ios --no-codesign`: Flutter's build cache keeps the ad hoc
signed `Flutter.framework` and does not sign it again. Clear the iOS build
output and build again:

```sh
rm -rf build/ios
```

A plain `xcodebuild` of the workspace (without `flutter build`) also leaves
the plugin frameworks unsigned (`0xe800801c`, "No code signature found");
build through `flutter run` / `flutter build ios`, or from Xcode after a
`flutter build ios --config-only`.

## What to try on the phone that the simulator cannot show

- **Horn detection** (RC → Start Sequence → Listen for Horn): a real horn
  within a few metres should read 85–90 dB and start the sequence. The
  meter tops out near 90 dB; detection needs 80 dB held for 0.3 s
  (`lib/features/timing/domain/horn_detector.dart`). Claps and speech
  should not trigger it.
- **Horn and haptics** on each signal of the 5-4-1-Go sequence.
- **Push notifications**: allow notifications at first launch, then send an
  RC broadcast from another device. The entitlement is `development`, so
  only debug/release builds signed with a development profile get pushes
  through the APNs sandbox. Firebase already has the APNs key for both
  environments.
- **GPS** in Race Mode and Live Wind, outdoors.

## Later: TestFlight

For other testers, archive with an App Store distribution profile
(Xcode → Product → Archive → Distribute App → App Store Connect). That
needs an App Store Connect app record for `org.sailsc.raceday`, and the
entitlement switches to `production` automatically on export.
