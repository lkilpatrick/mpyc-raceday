import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

/// GPS updates that do not depend on Google's Location Accuracy setting.
///
/// On Android, Geolocator uses Google Play services by default. If the user
/// declines Google's "Location Accuracy" prompt (or Play services is
/// missing), that stream either fails at once ("Location error") or never
/// delivers a fix, so Live Wind and race tracking recorded nothing. Android
/// therefore reads the platform GPS provider (LocationManager), which needs
/// no extra consent and is what a boat on the water relies on anyway, and
/// only falls back to Play services if that fails. Other platforms are
/// unchanged.
Stream<Position> positionUpdates({
  LocationAccuracy accuracy = LocationAccuracy.high,
  int distanceFilter = 0,
  LocationSettings? settings,
  @visibleForTesting bool? android,
  @visibleForTesting
  Stream<Position> Function(LocationSettings settings)? source,
}) {
  final isAndroid =
      android ?? (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);
  final open =
      source ??
      (LocationSettings s) => Geolocator.getPositionStream(locationSettings: s);
  final requested =
      settings ??
      LocationSettings(accuracy: accuracy, distanceFilter: distanceFilter);
  if (!isAndroid) return open(requested);
  final androidSettings = requested is AndroidSettings ? requested : null;

  late final StreamController<Position> out;
  StreamSubscription<Position>? sub;
  var fellBack = false;

  void listen({required bool forceLocationManager}) {
    sub =
        open(
          AndroidSettings(
            accuracy: requested.accuracy,
            distanceFilter: requested.distanceFilter,
            timeLimit: requested.timeLimit,
            intervalDuration: androidSettings?.intervalDuration,
            foregroundNotificationConfig:
                androidSettings?.foregroundNotificationConfig,
            useMSLAltitude: androidSettings?.useMSLAltitude ?? false,
            forceLocationManager: forceLocationManager,
          ),
        ).listen(
          out.add,
          onError: (Object e, StackTrace st) {
            if (!fellBack && e is! PermissionDeniedException) {
              fellBack = true;
              unawaited(sub?.cancel());
              listen(forceLocationManager: false);
            } else {
              out.addError(e, st);
            }
          },
          onDone: () {
            if (!out.isClosed) unawaited(out.close());
          },
        );
  }

  out = StreamController<Position>(
    onListen: () => listen(forceLocationManager: true),
    onPause: () => sub?.pause(),
    onResume: () => sub?.resume(),
    onCancel: () => sub?.cancel(),
  );
  return out.stream;
}
