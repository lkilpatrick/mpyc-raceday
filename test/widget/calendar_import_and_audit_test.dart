import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/admin/presentation/web/system_settings_page.dart';
import 'package:mpyc_raceday/features/crew_assignment/data/crew_calendar_csv.dart';
import 'package:mpyc_raceday/features/crew_assignment/domain/crew_assignment_repository.dart';
import 'package:mpyc_raceday/features/crew_assignment/presentation/crew_assignment_providers.dart';
import 'package:mpyc_raceday/features/crew_assignment/presentation/web/calendar_import_dialog.dart';
import 'package:mpyc_raceday/shared/services/audit_service.dart';
import 'package:raceday_domain/data.dart' as d;

class _FakeAuditRepo implements d.AuditRepository {
  final entries = <d.AuditEntry>[];
  bool failWrites = false;

  @override
  Future<void> log(d.AuditEntry entry) async {
    if (failWrites) throw StateError('RLS denied');
    entries.add(entry);
  }

  @override
  Stream<List<d.AuditEntry>> watchLog(String clubId, {int limit = 200}) =>
      Stream.value(entries.where((e) => e.clubId == clubId).toList());
}

class _FakeCalendarRepo implements CrewAssignmentRepository {
  final imported = <RaceEvent>[];

  @override
  Future<CalendarImportResult> importCalendar(
    List<Map<String, String>> mappedRows,
  ) async {
    var created = 0;
    var skipped = 0;
    final errors = <String>[];
    for (final row in mappedRows) {
      switch (CrewCalendarCsv.parseRow(row)) {
        case CsvEvent(:final event):
          imported.add(event);
          created++;
        case CsvSkip():
          skipped++;
        case CsvError(:final message):
          errors.add(message);
          skipped++;
      }
    }
    return CalendarImportResult(
      created: created,
      updated: 0,
      skipped: skipped,
      errors: errors,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('CrewCalendarCsv.parseCsvText', () {
    test('parses the real 2026 MPYC Master Race Calendar CSV cleanly', () {
      final file = File(
        'assets/racecalendar/2026_MPYC_MasterRaceCalendar - MPYC 2026 Race Calendar.csv',
      );
      expect(file.existsSync(), isTrue);

      final parsed = CrewCalendarCsv.parseCsvText(file.readAsStringSync());
      expect(parsed.headers, containsAll(['Title', 'Start Date', 'Start Time']));
      expect(parsed.rows, isNotEmpty);

      var events = 0;
      final errors = <String>[];
      for (final row in parsed.rows) {
        switch (CrewCalendarCsv.parseRow(row)) {
          case CsvEvent():
            events++;
          case CsvSkip():
            break;
          case CsvError(:final message):
            errors.add(message);
        }
      }

      expect(errors, isEmpty, reason: 'Unexpected parse errors: $errors');
      expect(events, greaterThan(50));

      // Verify quoted title with commas survived intact.
      expect(
        parsed.rows.any((r) => r['Title'] == 'One Design Summer 1, 2, & 3'),
        isTrue,
      );
    });
  });

  group('CalendarImportDialog', () {
    testWidgets(
      'imports MPYC CSV with revision banner & quoted commas and logs audit entry',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final repo = _FakeCalendarRepo();
        final auditRepo = _FakeAuditRepo();
        final audit = AuditService(
          repository: auditRepo,
          clubId: 'mpyc',
          defaultUserId: 'admin-1',
          defaultUserName: 'Admin User',
        );

        const csv = '''
Revision 02/04/2026,,,,,,,,
Title,Start Date,Start Time,Description,Location,Contact,Extra Info,RC Fleet,Race Committee
"One Design Summer 1, 2, & 3","Sunday, June 14, 2026",1:00 PM,Shields/S22,MPYC,,BOATS: DW,PHRF,
Sunset Series 1,"Wednesday, March 25, 2026",6:00 PM,All,MPYC,,Boats: DW,All,
''';

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              crewAssignmentRepositoryProvider.overrideWithValue(repo),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: CalendarImportDialog(
                  initialCsvText: csv,
                  auditService: audit,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Step 0: Upload preview shows 2 parsed rows
        expect(find.text('Parsed rows: 2'), findsOneWidget);

        // Step 1: Column Mapping (verifies no DropdownButton assertion crash)
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
        expect(find.text('Title *'), findsOneWidget);
        expect(find.text('Start Date *'), findsOneWidget);

        // Step 2: Validation Preview (verifies MPYC dates pass validation)
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
        expect(find.text('Ready to import 2 event(s).'), findsOneWidget);
        expect(find.text('No validation issues found.'), findsOneWidget);

        // Step 3: Confirm & Run Import
        await tester.tap(find.text('Next'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Run Import'));
        await tester.pumpAndSettle();

        expect(find.text('Created: 2'), findsOneWidget);
        expect(find.text('Updated: 0'), findsOneWidget);

        expect(
          repo.imported.map((e) => e.name),
          containsAll(['One Design Summer 1, 2, & 3', 'Sunset Series 1']),
        );

        expect(auditRepo.entries, hasLength(1));
        expect(auditRepo.entries.single.action, 'import_calendar');
        expect(auditRepo.entries.single.category, 'crew');
        expect(auditRepo.entries.single.details['created'], 2);
      },
    );
  });

  group('AuditService & AuditLogTab', () {
    test(
      'AuditService logs structured entries and swallows write errors',
      () async {
        final repo = _FakeAuditRepo();
        final service = AuditService(
          repository: repo,
          clubId: 'mpyc',
          defaultUserId: 'u1',
          defaultUserName: 'Jane Admin',
        );

        await service.log(
          action: 'create_member',
          entityType: 'member',
          entityId: 'm-123',
          category: 'settings',
          details: {'memberName': 'Alex Skipper'},
        );
        expect(repo.entries, hasLength(1));
        expect(repo.entries.single.userName, 'Jane Admin');
        expect(repo.entries.single.action, 'create_member');
        expect(repo.entries.single.details['memberName'], 'Alex Skipper');

        repo.failWrites = true;
        await expectLater(
          service.log(
            action: 'delete_member',
            entityType: 'member',
            entityId: 'm-123',
            category: 'settings',
          ),
          completes,
        );
      },
    );

    testWidgets('AuditLogTab renders entries and filters by category', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final entries = [
        d.AuditEntry(
          id: 1,
          clubId: 'mpyc',
          action: 'add_role',
          userName: 'Luke Admin',
          category: 'settings',
          entityType: 'member',
          entityId: 'm1',
          details: const {'role': 'rc_chair'},
          createdAt: DateTime.utc(2026, 12, 13, 18),
        ),
        d.AuditEntry(
          id: 2,
          clubId: 'mpyc',
          action: 'import_calendar',
          userName: 'Luke Admin',
          category: 'crew',
          entityType: 'race_calendar',
          entityId: '2026.csv',
          details: const {'created': 42},
          createdAt: DateTime.utc(2026, 12, 13, 19),
        ),
      ];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AuditLogTab(auditStream: Stream.value(entries)),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('add role'), findsOneWidget);
      expect(find.text('import calendar'), findsOneWidget);

      await tester.tap(find.text('All Actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Crew / Events').last);
      await tester.pumpAndSettle();

      expect(find.text('import calendar'), findsOneWidget);
      expect(find.text('add role'), findsNothing);
    });

    testWidgets('AuditLogTab displays stream errors clearly', (tester) async {
      final ctrl = StreamController<List<d.AuditEntry>>();
      addTearDown(ctrl.close);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: AuditLogTab(auditStream: ctrl.stream)),
        ),
      );
      ctrl.addError(StateError('permission denied'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Unable to load audit log'), findsOneWidget);
      expect(find.text('No audit log entries'), findsNothing);
    });

    test('formatAuditDetails summarises trigger changes and hides redacted values', () {
      expect(
        formatAuditDetails({
          'label': 'Saturday Series R3',
          'is_demo': true,
          'changes': {
            'session_status': {'from': 'setup', 'to': 'running'},
            'email': {'changed': true},
            'roles': {'from': ['crew'], 'to': ['crew', 'rc_chair']},
          },
          'event_id': 'e1',
        }),
        'Saturday Series R3, [demo], session_status: setup → running, '
        'email changed, roles: crew → crew, rc_chair',
      );
      expect(formatAuditDetails({'role': 'rc_chair'}), 'role: rc_chair');
      expect(formatAuditDetails(null), '');
    });

    testWidgets('AuditLogTab shows database-trigger entries under Race Control', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final entries = [
        d.AuditEntry(
          id: 3,
          clubId: 'mpyc',
          action: 'race_event.status_changed',
          userName: 'Rita Chair',
          category: 'race',
          entityType: 'race_event',
          entityId: 'e1',
          details: const {
            'label': 'Audit Race',
            'changes': {
              'session_status': {'from': 'setup', 'to': 'running'},
            },
          },
          source: 'db',
          createdAt: DateTime.utc(2026, 12, 13, 20),
        ),
        d.AuditEntry(
          id: 4,
          clubId: 'mpyc',
          action: 'maintenance_request.created',
          userName: 'system',
          category: 'maintenance',
          entityType: 'maintenance_request',
          entityId: 'r1',
          source: 'db',
          createdAt: DateTime.utc(2026, 12, 13, 21),
        ),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: AuditLogTab(auditStream: Stream.value(entries))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('race event.status changed'), findsOneWidget);
      expect(
        find.text('Audit Race, session_status: setup → running'),
        findsOneWidget,
      );
      await tester.tap(find.text('All Actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Race Control').last);
      await tester.pumpAndSettle();
      expect(find.text('race event.status changed'), findsOneWidget);
      expect(find.text('maintenance request.created'), findsNothing);
    });
  });
}
