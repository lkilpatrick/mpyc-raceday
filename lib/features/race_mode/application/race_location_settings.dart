import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// Builds [LocationSettings] tuned for active-race background GPS tracking.
///
/// On Android this attaches an ongoing foreground-service notification so GPS
/// updates continue while the screen is off or another app is open. On iOS it
/// enables background location updates with the blue status indicator and
/// maritime navigation activity type (paired with `UIBackgroundModes` = `location`).
LocationSettings buildRaceLocationSettings({
  String? notificationText,
  bool forceLocationManager = false,
}) {
  const accuracy = LocationAccuracy.bestForNavigation;
  const distanceFilter = 5;

  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      return AndroidSettings(
        accuracy: accuracy,
        distanceFilter: distanceFilter,
        forceLocationManager: forceLocationManager,
        intervalDuration: const Duration(seconds: 5),
        foregroundNotificationConfig: ForegroundNotificationConfig(
          notificationTitle: 'RaceDay GPS active',
          notificationText:
              notificationText ?? 'Recording boat track in the background',
          notificationChannelName: 'Active Race GPS',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    case TargetPlatform.iOS:
      return AppleSettings(
        accuracy: accuracy,
        distanceFilter: distanceFilter,
        activityType: ActivityType.otherNavigation,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
      );
    default:
      return const LocationSettings(
        accuracy: accuracy,
        distanceFilter: distanceFilter,
      );
  }
}
