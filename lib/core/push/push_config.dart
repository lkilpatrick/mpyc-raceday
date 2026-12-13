import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Firebase Cloud Messaging settings, supplied per club with `--dart-define`
/// (see docs/PUSH_SETUP.md). These are client identifiers, not secrets.
/// When they are missing for the current platform, push stays off and the
/// app runs exactly as before.
abstract final class PushConfig {
  static const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const androidAppId = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const androidApiKey = String.fromEnvironment(
    'FIREBASE_ANDROID_API_KEY',
  );
  static const iosAppId = String.fromEnvironment('FIREBASE_IOS_APP_ID');
  static const iosApiKey = String.fromEnvironment('FIREBASE_IOS_API_KEY');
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
