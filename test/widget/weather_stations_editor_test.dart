import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/weather/presentation/widgets/weather_stations_editor.dart';
import 'package:mpyc_raceday/shared/services/audit_service.dart';
import 'package:raceday_domain/data.dart' as d;

class _FakeAuditRepo implements d.AuditRepository {
  final entries = <d.AuditEntry>[];

  @override
  Future<void> log(d.AuditEntry entry) async => entries.add(entry);

  @override
  Stream<List<d.AuditEntry>> watchLog(String clubId, {int limit = 200}) =>
      Stream.value(entries);
}

void main() {
  testWidgets(
    'WeatherStationsEditor lists, adds, edits, promotes primary, and removes stations',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      var saved = <WeatherStationConfig>[];
      final auditRepo = _FakeAuditRepo();
      final audit = AuditService(
        repository: auditRepo,
        clubId: 'mpyc',
        defaultUserId: 'admin',
        defaultUserName: 'Admin',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: WeatherStationsEditor(
                shrinkWrap: true,
                auditService: audit,
                initialStations: const [
                  WeatherStationConfig(
                    id: 'MPYC_AMBIENT',
                    name: 'Club Station',
                    type: 'ambient',
                    lat: 36.602,
                    lon: -121.890,
                    isPrimary: true,
                    dashboardId: 'dash-1',
                  ),
                  WeatherStationConfig(
                    id: 'KMRY',
                    name: 'Monterey Airport',
                    type: 'nws',
                    lat: 36.590,
                    lon: -121.849,
                  ),
                ],
                onSaveStations: (list) async {
                  saved = list;
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Club Station'), findsOneWidget);
      expect(find.text('Monterey Airport'), findsOneWidget);
      expect(find.text('PRIMARY'), findsOneWidget);

      // Add a third station
      await tester.tap(find.text('Add Station'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Station ID *'),
        'KOAR',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Display Name *'),
        'Marina Airport',
      );
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();

      expect(saved, hasLength(3));
      expect(saved.last.id, 'KOAR');
      expect(find.text('Marina Airport'), findsOneWidget);

      // Promote KMRY to primary
      await tester.tap(find.byTooltip('Set as primary station').first);
      await tester.pumpAndSettle();
      expect(saved.firstWhere((s) => s.id == 'KMRY').isPrimary, isTrue);
      expect(saved.firstWhere((s) => s.id == 'MPYC_AMBIENT').isPrimary, isFalse);

      // Remove KOAR
      await tester.tap(find.byTooltip('Remove station').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(saved, hasLength(2));
      expect(saved.any((s) => s.id == 'KOAR'), isFalse);
      expect(auditRepo.entries, hasLength(3));
    },
  );
}
