import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/clock.dart';
import 'package:mpyc_raceday/features/timing/application/start_sequence_controller.dart';
import 'package:mpyc_raceday/features/timing/data/models/timing_models.dart';
import 'package:mpyc_raceday/features/timing/presentation/mobile/start_sequence_screen.dart';
import 'package:mpyc_raceday/features/timing/presentation/timing_providers.dart';

import '../helpers/timing_fakes.dart';

void main() {
  group('StartSequenceScreen', () {
    late DateTime now;
    late FakeTimingRepository repo;
    late FakeSignals signals;
    late RecordingEffects effects;
    final t0 = DateTime.utc(2026, 6, 1, 18);

    Future<void> pumpScreen(WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(430, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => now),
            timingRepositoryProvider.overrideWithValue(repo),
            signalControllerProvider.overrideWithValue(signals),
            startSequenceEffectsProvider.overrideWithValue(effects),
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
      await tester.tap(find.text('MANUAL START (Override)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('START NOW'));
      await tester.pump();
      await advance(tester, const Duration(seconds: 5));

      await tester.tap(find.text('ADVANCE TO PREP (4:00)'));
      await tester.pump();
      expect(find.text('04:00'), findsOneWidget);
      expect(signals.fired, ['warning', 'prep']);
      expect(find.text('ADVANCE TO PREP DOWN (1:00)'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    });
  });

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
