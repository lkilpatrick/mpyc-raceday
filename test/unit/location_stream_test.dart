import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mpyc_raceday/core/location_stream.dart';

Position _pos(double lat) => Position(
  latitude: lat,
  longitude: -121.9,
  timestamp: DateTime(2026, 12, 13),
  accuracy: 5,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  test('Android reads LocationManager first and falls back to fused', () async {
    final opened = <bool>[];
    final stream = positionUpdates(
      android: true,
      source: (s) {
        final force = (s as AndroidSettings).forceLocationManager;
        opened.add(force);
        return force
            ? Stream.error(const LocationServiceDisabledException())
            : Stream.value(_pos(36.6));
      },
    );
    expect((await stream.first).latitude, 36.6);
    expect(opened, [true, false]);
  });

  test('a permission error is passed on, not retried', () async {
    var opens = 0;
    final stream = positionUpdates(
      android: true,
      source: (_) {
        opens++;
        return Stream.error(const PermissionDeniedException('no'));
      },
    );
    await expectLater(stream, emitsError(isA<PermissionDeniedException>()));
    expect(opens, 1);
  });

  test('other platforms use the plain settings once', () async {
    final seen = <LocationSettings>[];
    final stream = positionUpdates(
      android: false,
      source: (s) {
        seen.add(s);
        return Stream.value(_pos(1));
      },
    );
    await stream.first;
    expect(seen.single, isNot(isA<AndroidSettings>()));
  });
}
