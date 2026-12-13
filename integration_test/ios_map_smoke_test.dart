import 'package:apple_maps_flutter/apple_maps_flutter.dart' as amaps;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mpyc_raceday/shared/widgets/race_map_view.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('RaceMapView renders native AppleMap on iOS with Monterey Bay marks',
      (tester) async {
    final controller = RaceMapController();
    const mpycCenter = LatLng(36.6022, -121.8899);
    final pins = [
      const RaceMapPin(
        id: 'mark_start',
        position: LatLng(36.6022, -121.8899),
        label: 'MPYC Start',
        subtitle: 'Start / Finish',
        color: Colors.red,
      ),
      const RaceMapPin(
        id: 'mark_a',
        position: LatLng(36.6120, -121.8850),
        label: 'Mark A',
        subtitle: 'Windward',
        color: Colors.orange,
      ),
      const RaceMapPin(
        id: 'mark_b',
        position: LatLng(36.6060, -121.8760),
        label: 'Mark B',
        subtitle: 'Wing',
        color: Colors.orange,
      ),
    ];
    final lines = [
      RaceMapLine(
        id: 'course',
        points: pins.map((p) => p.position).toList(),
        color: Colors.blue,
        width: 3,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: AppBar(title: const Text('iOS AppleMap Verification')),
          body: RaceMapView(
            initialCenter: mpycCenter,
            initialZoom: 13.5,
            pins: pins,
            lines: lines,
            controller: controller,
          ),
        ),
      ),
    );

    await tester.pump(const Duration(seconds: 4));

    expect(find.byType(amaps.AppleMap), findsOneWidget);

    controller.move(const LatLng(36.6065, -121.8840), 13.8);
    await tester.pump(const Duration(seconds: 4));
  });
}
