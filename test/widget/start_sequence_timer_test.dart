import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/clock.dart';
import 'package:mpyc_raceday/features/courses/data/models/fleet_broadcast.dart';
import 'package:mpyc_raceday/features/rc_race/data/models/race_session.dart';
import 'package:mpyc_raceday/features/timing/application/start_sequence_controller.dart';
import 'package:mpyc_raceday/features/timing/data/models/timing_models.dart';
import 'package:mpyc_raceday/features/timing/presentation/mobile/start_sequence_screen.dart';
import 'package:mpyc_raceday/features/timing/presentation/timing_providers.dart';

import '../helpers/race_control_fakes.dart';
import '../helpers/timing_fakes.dart';

void registerSequenceTests() {
  group('StartSequenceScreen', () {
    late DateTime now;
    late FakeTimingRepository repo;
    late FakeSignals signals;
    late RecordingEffects effects;
    late FakeRcRaceRepository sessions;
    late FakeBroadcasts broadcasts;
    late FakeDemoFleet demo;
    final t0 = DateTime.utc(2026, 6, 1, 18);

    Future<void> pumpScreen(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => now),
            timingRepositoryProvider.overrideWithValue(repo),
            signalControllerProvider.overrideWithValue(signals),
            startSequenceEffectsProvider.overrideWithValue(effects),
            ...raceControlOverrides(
              sessions: sessions,
              broadcasts: broadcasts,
              demo: demo,
            ),
          ],
          child: const MaterialApp(home: StartSequenceScreen(eventId: 'e1')),
        ),
      );
    }

    Future<void> advance(WidgetTester tester, Duration d) async {
      now = now.add(d);
      await tester.pump(StartSequenceController.tickInterval);
    }

    setUp(() {
      now = t0;
      repo = FakeTimingRepository();
      signals = FakeSignals(() => now);
      effects = RecordingEffects();
      sessions = FakeRcRaceRepository(testSession(id: 'e1'));
      broadcasts = FakeBroadcasts();
      demo = FakeDemoFleet();
    });

    Future<void> manualStart(WidgetTester tester) async {
      await tester.ensureVisible(find.text('MANUAL START (Override)'));
      await tester.tap(find.text('MANUAL START (Override)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('START NOW'));
      await tester.pump();
    }

    Future<void> abandonWith(
      WidgetTester tester,
      Finder button,
      String reason,
    ) async {
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      await tester.tap(find.text(reason));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('abandon mid-countdown stops the clock and blocks a restart', (
      tester,
    ) async {
      await pumpScreen(tester);
      await manualStart(tester);
      await advance(tester, const Duration(seconds: 61));
      expect(signals.fired, ['warning', 'prep']);

      await abandonWith(tester, find.text('ABANDON\nRACE'), 'Too Little Wind');
      await advance(tester, const Duration(minutes: 5));

      expect(signals.fired, ['warning', 'prep'], reason: 'no more signals');
      expect(find.textContaining('Race abandoned. No start'), findsOneWidget);
      expect(find.text('MANUAL START (Override)'), findsNothing);
      expect(find.text('LISTEN FOR HORN'), findsNothing);
      expect(find.text('05:00'), findsOneWidget);
      expect(sessions.session.status, RaceSessionStatus.abandoned);
      expect(broadcasts.sent.single.type, BroadcastType.abandonTooLittleWind);
      expect(effects.horns, [3]);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('abandon after the gun stops the race clock', (tester) async {
      await pumpScreen(tester);
      await manualStart(tester);
      await advance(tester, const Duration(minutes: 5, seconds: 20));
      await tester.pump();
      expect(find.text('RACING'), findsWidgets);
      expect(sessions.session.status, RaceSessionStatus.running);

      await abandonWith(tester, find.text('ABANDON\nRACE'), 'Safety Concern');
      await advance(tester, const Duration(seconds: 30));

      expect(find.text('05:00'), findsOneWidget, reason: 'race clock stopped');
      expect(find.textContaining('Race abandoned. No start'), findsOneWidget);
      expect(sessions.session.status, RaceSessionStatus.abandoned);
      expect(sessions.session.abandonedReason, 'Safety concern');
      expect(repo.starts['rs-1']!.isAbandoned, isTrue);
      await tester.pumpWidget(const SizedBox());
    });

    for (final recall in [true, false]) {
      final action = recall ? 'Recall' : 'Postpone';
      testWidgets('$action after the gun clears the start and allows restart', (
        tester,
      ) async {
        await pumpScreen(tester);
        await manualStart(tester);
        await advance(tester, const Duration(minutes: 5, seconds: 20));
        await tester.pump();
        expect(sessions.session.startTime, isNotNull);

        final button = find.text(recall ? 'GENERAL\nRECALL' : 'POSTPONE');
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        await tester.tap(find.text(action));
        await tester.pumpAndSettle();

        expect(sessions.session.status, RaceSessionStatus.startPending);
        expect(sessions.session.startTime, isNull);
        final start = repo.starts['rs-1']!;
        expect(recall ? start.isGeneralRecall : start.isPostponed, isTrue);
        expect(
          broadcasts.sent.single.type,
          recall ? BroadcastType.generalRecall : BroadcastType.postponement,
        );
        await manualStart(tester);
        expect(find.text('SEQUENCE RUNNING'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      });
    }

    testWidgets('postpone, then abandon with no sequence running', (
      tester,
    ) async {
      await pumpScreen(tester);
      await manualStart(tester);
      await advance(tester, const Duration(seconds: 30));
      await tester.ensureVisible(find.text('POSTPONE'));
      await tester.tap(find.text('POSTPONE'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Postpone'));
      await tester.pump();
      await tester.pump();
      expect(find.text('MANUAL START (Override)'), findsOneWidget);
      expect(broadcasts.sent.single.type, BroadcastType.postponement);

      await abandonWith(tester, find.byKey(const Key('idle_abandon')), 'Other');
      expect(find.textContaining('Race abandoned. No start'), findsOneWidget);
      expect(sessions.session.status, RaceSessionStatus.abandoned);
      expect(broadcasts.sent.last.type, BroadcastType.abandonment);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('abandoned on another phone stops this sequence', (
      tester,
    ) async {
      await pumpScreen(tester);
      await manualStart(tester);
      await advance(tester, const Duration(seconds: 70));
      sessions.setRemotely(
        testSession(id: 'e1', status: RaceSessionStatus.abandoned),
      );
      await tester.pump();
      await advance(tester, const Duration(minutes: 5));
      expect(signals.fired, ['warning', 'prep']);
      expect(find.textContaining('Race abandoned. No start'), findsOneWidget);
      expect(effects.horns, isEmpty);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('shows a full sequence and READY before starting', (
      tester,
    ) async {
      await pumpScreen(tester);
      expect(find.text('05:00'), findsOneWidget);
      expect(find.text('READY'), findsOneWidget);
      expect(find.text('MANUAL START (Override)'), findsOneWidget);
    });

    testWidgets('manual start runs the countdown from the wall clock', (
      tester,
    ) async {
      await pumpScreen(tester);
      await tester.ensureVisible(find.text('MANUAL START (Override)'));
      await tester.tap(find.text('MANUAL START (Override)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('START NOW'));
      await tester.pump();

      expect(find.text('SEQUENCE RUNNING'), findsOneWidget);
      expect(signals.fired, ['warning']);

      await advance(tester, const Duration(seconds: 61));
      expect(find.text('03:59'), findsOneWidget);
      expect(signals.fired, ['warning', 'prep']);

      // A long gap (phone locked) still lands on the right time and signals.
      await advance(tester, const Duration(minutes: 4));
      expect(find.text('RACING'), findsWidgets);
      expect(find.text('00:01'), findsOneWidget); // +00:01 after the start
      expect(signals.fired, ['warning', 'prep', 'prepDown', 'start']);

      // Dispose the screen so the ticker stops.
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('advance skips to the preparatory signal', (tester) async {
      await pumpScreen(tester);
      await tester.ensureVisible(find.text('MANUAL START (Override)'));
      await tester.tap(find.text('MANUAL START (Override)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('START NOW'));
      await tester.pump();
      await advance(tester, const Duration(seconds: 5));

      await tester.ensureVisible(find.text('ADVANCE TO PREP (4:00)'));
      await tester.tap(find.text('ADVANCE TO PREP (4:00)'));
      await tester.pump();
      expect(find.text('04:00'), findsOneWidget);
      expect(signals.fired, ['warning', 'prep']);
      expect(find.text('ADVANCE TO PREP DOWN (1:00)'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    });
  });
}

void main() {
  registerSequenceTests();
  group('RaceStart model', () {
    test('copyWith updates fields', () {
      const start = RaceStart(
        id: 'rs1',
        eventId: 'e1',
        raceNumber: 1,
        className: 'Fleet',
      );
      final warningTime = DateTime(2024, 6, 15, 13);
      final updated = start.copyWith(
        warningSignalTime: warningTime,
        isGeneralRecall: true,
      );
      expect(updated.warningSignalTime, warningTime);
      expect(updated.isGeneralRecall, isTrue);
      expect(updated.id, 'rs1');
    });
  });
}
