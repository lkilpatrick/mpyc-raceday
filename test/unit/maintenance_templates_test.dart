import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/maintenance/domain/maintenance_repository.dart';
import 'package:mpyc_raceday/features/maintenance/domain/maintenance_templates.dart';
import 'package:mpyc_raceday/features/maintenance/presentation/web/maintenance_schedule_page.dart';

void main() {
  final now = DateTime(2026, 12, 13);

  test('every template has a positive interval and an asset kind', () {
    final ids = <String>{};
    for (final t in maintenanceTemplates) {
      expect(t.intervalDays, greaterThan(0), reason: t.id);
      expect(t.appliesTo, isNotEmpty, reason: t.id);
      expect(ids.add(t.id), isTrue, reason: 'duplicate id ${t.id}');
    }
  });

  test('each club asset gets a sensible template set', () {
    for (final entry in clubMaintenanceAssets.entries) {
      expect(templatesFor(entry.value), isNotEmpty, reason: entry.key);
    }
    final equipment = templatesFor(MaintenanceAssetKind.raceEquipment)
        .map((t) => t.id);
    expect(equipment, containsAll(['flags', 'horn', 'marks']));
    expect(equipment, isNot(contains('engine_service')));
    final signal = templatesFor(assetKindFor("Duncan's Watch")).map((t) => t.id);
    expect(signal, containsAll(['engine_service', 'rigging', 'safety_gear']));
  });

  test('scheduleFromTemplate sets the first due date and skips duplicates', () {
    final t = maintenanceTemplates.firstWhere((t) => t.id == 'battery');
    final item = scheduleFromTemplate(t, 'Mark Boat', now: now)!;
    expect(item.id, isEmpty);
    expect(item.boatName, 'Mark Boat');
    expect(item.intervalDays, 30);
    expect(item.nextDueAt, now.add(const Duration(days: 30)));

    expect(
      scheduleFromTemplate(t, 'Mark Boat', now: now, existing: [item]),
      isNull,
    );
    expect(
      scheduleFromTemplate(t, 'Safety Boat', now: now, existing: [item]),
      isNotNull,
    );
  });

  testWidgets('template picker returns the selected new items', (tester) async {
    final existing = [
      const ScheduledMaintenance(
        id: 'a',
        boatName: 'Race Equipment',
        title: 'Signal flag inventory',
        description: '',
        intervalDays: 60,
      ),
    ];
    List<ScheduledMaintenance>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showDialog<List<ScheduledMaintenance>>(
                context: context,
                builder: (_) => MaintenanceTemplatePicker(
                  initialBoat: 'Race Equipment',
                  existing: existing,
                  now: now,
                ),
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Already scheduled'), findsOneWidget);
    // Untick the horns template, keep the rest.
    await tester.tap(find.byKey(const Key('template-horn')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('apply-templates')));
    await tester.pumpAndSettle();

    final titles = result!.map((s) => s.title).toList();
    expect(titles, isNot(contains('Signal flag inventory')));
    expect(titles, isNot(contains('Horns and sound signals')));
    expect(titles, containsAll(['Inflatable marks and anchors', 'RC kit bag']));
    expect(result!.every((s) => s.boatName == 'Race Equipment'), isTrue);
  });
}
