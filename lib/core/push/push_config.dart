import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Firebase Cloud Messaging settings, supplied per club with `--dart-define`
/// (see docs/PUSH_SETUP.md). These are client identifiers, not secrets.
/// When they are missing for the current platform, push stays off.
abstract final class PushConfig {
  // MPYC builds default to the existing `mpyc-raceday` Firebase project
  // (the same client values were in the old google-services.json and
  // GoogleService-Info.plist). Other clubs must pass their own.
  static const _mpyc =
      String.fromEnvironment('CLUB_SLUG', defaultValue: 'mpyc') == 'mpyc';
  static const projectId = String.fromEnvironment(
    'FIREBASE_PROJECT_ID',
    defaultValue: _mpyc ? 'mpyc-raceday' : '',
  );
  static const senderId = String.fromEnvironment(
    'FIREBASE_SENDER_ID',
    defaultValue: _mpyc ? '856196031997' : '',
  );
  static const androidAppId = String.fromEnvironment(
    'FIREBASE_ANDROID_APP_ID',
    defaultValue: _mpyc ? '1:856196031997:android:34c6622025196fd2dee594' : '',
  );
  static const androidApiKey = String.fromEnvironment(
    'FIREBASE_ANDROID_API_KEY',
    defaultValue: _mpyc ? 'AIzaSyBoUsNPkETrElHPra20C4rkvvuBfCFKDww' : '',
  );
  static const iosAppId = String.fromEnvironment(
    'FIREBASE_IOS_APP_ID',
    defaultValue: _mpyc ? '1:856196031997:ios:9c0eea4886beaac9dee594' : '',
  );
  static const iosApiKey = String.fromEnvironment(
    'FIREBASE_IOS_API_KEY',
    defaultValue: _mpyc ? 'AIzaSyDaeV3UQDDyu4b3EvYcaP4QqLc47ClPHJo' : '',
  );
  static const iosBundleId = String.fromEnvironment(
    'FIREBASE_IOS_BUNDLE_ID',
    defaultValue: 'org.sailsc.raceday',
  );

  /// Options for [platform], or null when push isn't configured there.
  static FirebaseOptions? optionsFor(
    TargetPlatform platform, {
    bool isWeb = kIsWeb,
    String projectId = projectId,
    String senderId = senderId,
    String androidAppId = androidAppId,
    String androidApiKey = androidApiKey,
    String iosAppId = iosAppId,
    String iosApiKey = iosApiKey,
    String iosBundleId = iosBundleId,
  }) {
    if (isWeb || projectId.isEmpty || senderId.isEmpty) return null;
    switch (platform) {
      case TargetPlatform.android:
        if (androidAppId.isEmpty || androidApiKey.isEmpty) return null;
        return FirebaseOptions(
          apiKey: androidApiKey,
          appId: androidAppId,
          messagingSenderId: senderId,
          projectId: projectId,
        );
      case TargetPlatform.iOS:
        if (iosAppId.isEmpty || iosApiKey.isEmpty) return null;
        return FirebaseOptions(
          apiKey: iosApiKey,
          appId: iosAppId,
          messagingSenderId: senderId,
          projectId: projectId,
          iosBundleId: iosBundleId,
        );
      default:
        return null;
    }
  }

  static String? platformName(TargetPlatform platform) => switch (platform) {
    TargetPlatform.android => 'android',
    TargetPlatform.iOS => 'ios',
    _ => null,
  };
}
