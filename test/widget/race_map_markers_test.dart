import 'dart:ui' as ui;

import 'package:apple_maps_flutter/apple_maps_flutter.dart' as amaps;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mpyc_raceday/shared/widgets/race_map_markers.dart';
import 'package:mpyc_raceday/shared/widgets/race_map_view.dart';

void main() {
  setUp(RaceMapMarkerRenderer.clearCache);

  test('quantizes headings into 15-degree buckets and computes bearings', () {
    expect(RaceMapMarkerSpec.quantizeHeading(null), 0);
    expect(RaceMapMarkerSpec.quantizeHeading(0), 0);
    expect(RaceMapMarkerSpec.quantizeHeading(7), 0);
    expect(RaceMapMarkerSpec.quantizeHeading(8), 1);
    expect(RaceMapMarkerSpec.quantizeHeading(359), 0);
    expect(RaceMapMarkerSpec.quantizeHeading(-90), 18); // 270 deg

    expect(bearingDegrees(36.60, -121.89, 36.61, -121.89), closeTo(0, 1));
    expect(bearingDegrees(36.60, -121.89, 36.60, -121.88), closeTo(90, 1));
    expect(bearingDegrees(36.61, -121.89, 36.60, -121.89), closeTo(180, 1));
    expect(bearingDegrees(36.60, -121.88, 36.60, -121.89), closeTo(270, 1));
  });

  testWidgets('renders cached Retina PNGs for boat, RC boat, and course mark', (
    tester,
  ) async {
    Future<(List<int>, ui.Image)> decodeSpec(RaceMapMarkerSpec spec) async {
      final bytes = await tester.runAsync(() => RaceMapMarkerRenderer.render(spec));
      expect(bytes, isNotNull);
      // PNG magic bytes: 89 50 4E 47
      expect(bytes!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      expect(RaceMapMarkerRenderer.getCached(spec), same(bytes));
      final codec = await tester.runAsync(() => ui.instantiateImageCodec(bytes));
      final frame = await tester.runAsync(() => codec!.getNextFrame());
      return (bytes, frame!.image);
    }

    final markSpec = RaceMapMarkerSpec(
      kind: RaceMapPinKind.mark,
      shortLabel: 'Mark X',
      color: Colors.orange,
      devicePixelRatio: 3.0,
    );
    final (_, markImg) = await decodeSpec(markSpec);
    expect(markImg.width, 108); // 36 * 3
    expect(markImg.height, 108);
    markImg.dispose();

    final selectedMarkSpec = RaceMapMarkerSpec(
      kind: RaceMapPinKind.mark,
      shortLabel: '1',
      color: Colors.green,
      isSelected: true,
      devicePixelRatio: 2.0,
    );
    final (_, selImg) = await decodeSpec(selectedMarkSpec);
    expect(selImg.width, 84); // 42 * 2
    expect(selImg.height, 84);
    selImg.dispose();

    final boatSpec = RaceMapMarkerSpec(
      kind: RaceMapPinKind.boat,
      shortLabel: 'DEMO-1',
      color: Colors.blue,
      headingDeg: 135,
      devicePixelRatio: 2.0,
    );
    final (_, boatImg) = await decodeSpec(boatSpec);
    expect(boatImg.width, 152); // 76 * 2
    expect(boatImg.height, 104); // 52 * 2
    boatImg.dispose();

    final rcSpec = RaceMapMarkerSpec(
      kind: RaceMapPinKind.rcBoat,
      shortLabel: 'RC',
      color: Colors.red,
      headingDeg: 45,
      devicePixelRatio: 2.0,
    );
    final (_, rcImg) = await decodeSpec(rcSpec);
    expect(rcImg.width, 152);
    expect(rcImg.height, 104);
    rcImg.dispose();
  });

  testWidgets('iOS AppleMap uses drawn boat/mark icons instead of default pins', (
    tester,
  ) async {
    const appleChannel = MethodChannel(
      'apple_maps_plugin.luisthein.de/apple_maps_0',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform_views, (call) async {
          return 0;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(appleChannel, (call) async => null);
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform_views, null);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(appleChannel, null);
    });

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      // Pre-populate cache on the real async isolate so AppleMap renders on frame 1.
      final boatPin = RaceMapPin(
        id: 'boat_1',
        position: const LatLng(36.608, -121.885),
        label: 'DEMO-1',
        shortLabel: 'DEMO-1',
        subtitle: '5.4 kn',
        color: Colors.blue,
        kind: RaceMapPinKind.boat,
        heading: 90,
      );
      final markPin = RaceMapPin(
        id: 'mark_1',
        position: const LatLng(36.605, -121.889),
        label: 'Mark 1',
        shortLabel: '1',
        color: Colors.orange,
        kind: RaceMapPinKind.mark,
      );

      await tester.runAsync(() async {
        await RaceMapMarkerRenderer.render(boatPin.markerSpec(3.0));
        await RaceMapMarkerRenderer.render(markPin.markerSpec(3.0));
      });

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 3.0),
          child: MaterialApp(
            home: Scaffold(
              body: RaceMapView(
                initialCenter: const LatLng(36.605, -121.889),
                pins: [boatPin, markPin],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final appleMap = tester.widget<amaps.AppleMap>(
        find.byType(amaps.AppleMap),
      );
      final annotations = appleMap.annotations!;
      expect(annotations.length, 2);

      final boatAnno = annotations.firstWhere(
        (a) => a.annotationId.value.startsWith('boat_1#'),
      );
      final markAnno = annotations.firstWhere(
        (a) => a.annotationId.value.startsWith('mark_1#'),
      );

      expect(boatAnno.icon, isNot(amaps.BitmapDescriptor.defaultAnnotation));
      expect(markAnno.icon, isNot(amaps.BitmapDescriptor.defaultAnnotation));
      expect(boatAnno.zIndex, greaterThan(markAnno.zIndex));
      expect(markAnno.anchor, const Offset(0.5, 0.5));
      expect(boatAnno.anchor.dx, 0.5);
      expect(boatAnno.anchor.dy, lessThan(0.5));

      // Steady heading move keeps the exact same annotationId for smooth animation.
      final movedBoat = RaceMapPin(
        id: 'boat_1',
        position: const LatLng(36.609, -121.884),
        label: 'DEMO-1',
        shortLabel: 'DEMO-1',
        color: Colors.blue,
        kind: RaceMapPinKind.boat,
        heading: 92, // same 15-degree bucket as 90
      );
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 3.0),
          child: MaterialApp(
            home: Scaffold(
              body: RaceMapView(
                initialCenter: const LatLng(36.605, -121.889),
                pins: [movedBoat, markPin],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final afterMove = tester.widget<amaps.AppleMap>(
        find.byType(amaps.AppleMap),
      );
      final movedAnno = afterMove.annotations!.firstWhere(
        (a) => a.annotationId.value.startsWith('boat_1#'),
      );
      expect(movedAnno.annotationId, boatAnno.annotationId);

      // Turning onto a new heading bucket updates the annotationId so MapKit
      // swaps in the freshly rotated sailboat hull UIImage.
      final turnedBoat = RaceMapPin(
        id: 'boat_1',
        position: const LatLng(36.610, -121.883),
        label: 'DEMO-1',
        shortLabel: 'DEMO-1',
        color: Colors.blue,
        kind: RaceMapPinKind.boat,
        heading: 180,
      );
      await tester.runAsync(
        () => RaceMapMarkerRenderer.render(turnedBoat.markerSpec(3.0)),
      );
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(devicePixelRatio: 3.0),
          child: MaterialApp(
            home: Scaffold(
              body: RaceMapView(
                initialCenter: const LatLng(36.605, -121.889),
                pins: [turnedBoat, markPin],
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      final afterTurn = tester.widget<amaps.AppleMap>(
        find.byType(amaps.AppleMap),
      );
      final turnedAnno = afterTurn.annotations!.firstWhere(
        (a) => a.annotationId.value.startsWith('boat_1#'),
      );
      expect(turnedAnno.annotationId, isNot(boatAnno.annotationId));

      await tester.pumpWidget(const SizedBox());
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
