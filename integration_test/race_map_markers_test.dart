import 'package:apple_maps_flutter/apple_maps_flutter.dart' as amaps;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mpyc_raceday/shared/widgets/race_map_markers.dart';
import 'package:mpyc_raceday/shared/widgets/race_map_view.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AppleMap renders drawn sailboat hulls and course mark buoys', (
    tester,
  ) async {
    RaceMapMarkerRenderer.clearCache();

    const marks = [
      ('1', LatLng(36.6050, -121.8895), Colors.green),
      ('X', LatLng(36.6150, -121.8820), Colors.orange),
      ('A', LatLng(36.6120, -121.8940), Colors.orange),
      ('B', LatLng(36.6080, -121.8780), Colors.orange),
    ];

    final pins = <RaceMapPin>[
      for (final (code, pos, color) in marks)
        RaceMapPin(
          id: 'mark_$code',
          position: pos,
          label: 'Mark $code',
          shortLabel: code,
          color: color,
          kind: RaceMapPinKind.mark,
        ),
      const RaceMapPin(
        id: 'boat_1',
        position: LatLng(36.6115, -121.8855),
        label: 'DEMO-1',
        shortLabel: 'DEMO-1',
        subtitle: '6.2 kn',
        color: Colors.blue,
        kind: RaceMapPinKind.boat,
        heading: 42,
      ),
      const RaceMapPin(
        id: 'boat_2',
        position: LatLng(36.6095, -121.8890),
        label: '101',
        shortLabel: '101',
        subtitle: '5.8 kn',
        color: Color(0xFF14B8A6),
        kind: RaceMapPinKind.boat,
        heading: 215,
      ),
      const RaceMapPin(
        id: 'boat_stale',
        position: LatLng(36.6075, -121.8840),
        label: '42',
        shortLabel: '42',
        subtitle: '0.0 kn',
        color: Colors.grey,
        kind: RaceMapPinKind.boat,
        heading: 310,
        isStale: true,
      ),
      const RaceMapPin(
        id: 'boat_rc',
        position: LatLng(36.6058, -121.8878),
        label: 'RC',
        shortLabel: 'RC',
        subtitle: '0.2 kn',
        color: Colors.red,
        kind: RaceMapPinKind.rcBoat,
        heading: 0,
      ),
    ];

    final lines = [
      RaceMapLine(
        id: 'course_line',
        points: [for (final (_, pos, _) in marks) pos, marks.first.$2],
        color: const Color(0xFF0D3B66),
        width: 3,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(title: const Text('Live Race Map')),
          body: RaceMapView(
            initialCenter: const LatLng(36.610, -121.886),
            initialZoom: 13.8,
            pins: pins,
            lines: lines,
          ),
        ),
      ),
    );

    // Wait for async canvas PNG rasterization and MapKit tile + annotation draw
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 250));
    }

    final appleMap = tester.widget<amaps.AppleMap>(find.byType(amaps.AppleMap));
    expect(appleMap.annotations!.length, pins.length);
    for (final a in appleMap.annotations!) {
      expect(a.icon, isNot(amaps.BitmapDescriptor.defaultAnnotation));
    }
  });
}
