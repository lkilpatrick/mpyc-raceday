import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/clock.dart';
import 'package:mpyc_raceday/features/timing/application/start_sequence_controller.dart';
import 'package:mpyc_raceday/features/timing/presentation/timing_providers.dart';
import 'package:raceday_domain/raceday_domain.dart';

import '../../helpers/race_control_fakes.dart';
import '../../helpers/timing_fakes.dart';

void main() {
  late DateTime now;
  late FakeTimingRepository repo;
  late FakeSignals signals;
  late RecordingEffects effects;
  late ProviderContainer container;
  const eventId = 'evt-1';

  final t0 = DateTime.utc(2026, 6, 1, 18);
  void setTime(int seconds) => now = t0.add(Duration(seconds: seconds));

  StartSequenceController controller() =>
      container.read(startSequenceControllerProvider(eventId).notifier);
  StartSequenceState state() =>
      container.read(startSequenceControllerProvider(eventId));

  setUp(() {
    now = t0;
    repo = FakeTimingRepository();
    signals = FakeSignals(() => now);
    effects = RecordingEffects();
    container = ProviderContainer(
      overrides: [
        clockProvider.overrideWithValue(() => now),
        timingRepositoryProvider.overrideWithValue(repo),
        signalControllerProvider.overrideWithValue(signals),
        startSequenceEffectsProvider.overrideWithValue(effects),
        ...raceControlOverrides(
          sessions: FakeRcRaceRepository(testSession()),
          broadcasts: FakeBroadcasts(),
          demo: FakeDemoFleet(),
        ),
      ],
    );
    // Keep the auto-dispose provider alive for the whole test.
    container.listen(startSequenceControllerProvider(eventId), (_, _) {});
  });

  tearDown(() => container.dispose());

  test('idle shows a full five-minute sequence', () {
    expect(state().isIdle, isTrue);
    expect(state().timeToStart, const Duration(minutes: 5));
  });

  test('runs 5-4-1-0 and records signal times', () async {
    await controller().begin(raceNumber: 2, className: 'PHRF A');
    expect(state().warningFlag, isTrue);
    expect(signals.fired, ['warning']);

    for (var s = 1; s <= 305; s++) {
      setTime(s);
      controller().tick();
    }
    await pumpEventQueue();
    await controller().pendingWrites;

    expect(signals.fired, ['warning', 'prep', 'prepDown', 'start']);
    expect(effects.signals, StartSignal.values);
    expect(state().isStarted, isTrue);
    expect(state().warningFlag, isFalse);
    expect(repo.created.single.raceNumber, 2);
    final last = repo.updates.last;
    expect(last.id, 'rs-1');
    expect(last.warningSignalTime, t0);
    expect(last.prepSignalTime, t0.add(const Duration(minutes: 1)));
    expect(last.startTime, t0.add(const Duration(minutes: 5)));
  });

  test('signals missed while the phone was locked still fire', () async {
    await controller().begin();
    setTime(270); // one tick, 4.5 minutes later
    controller().tick();
    await pumpEventQueue();
    expect(signals.fired, ['warning', 'prep', 'prepDown']);
    expect(state().timeToStart, const Duration(seconds: 30));
  });

  test('countdown keeps running while the race start save is slow', () async {
    repo.holdCreate = Completer<void>();
    await controller().begin();
    setTime(61);
    controller().tick();
    await pumpEventQueue();
    expect(state().preparatoryFlag, isTrue);
    expect(repo.created, isEmpty);

    repo.holdCreate!.complete();
    await controller().pendingWrites;
    expect(
      repo.updates.last.prepSignalTime,
      t0.add(const Duration(seconds: 61)),
    );
  });

  test('advance jumps to the next signal and makes it once', () async {
    await controller().begin();
    setTime(20);
    controller().advanceToNextSignal();
    await pumpEventQueue();
    expect(signals.fired, ['warning', 'prep']);
    expect(state().timeToStart, const Duration(minutes: 4));
    setTime(21);
    controller().tick();
    await pumpEventQueue();
    expect(signals.fired, ['warning', 'prep']);
  });

  test('general recall resets to idle and records the recall', () async {
    await controller().begin();
    setTime(30);
    controller().tick();
    await controller().generalRecall();
    await controller().pendingWrites;
    expect(state().isIdle, isTrue);
    expect(signals.fired.last, 'generalRecall');
    expect(repo.updates.last.isGeneralRecall, isTrue);
  });

  test(
    'X flag stays up until four minutes after the start (RRS 29.1)',
    () async {
      await controller().begin();
      setTime(300);
      controller().tick();
      await controller().individualRecall();
      setTime(300 + 239);
      controller().tick();
      expect(state().individualRecallFlag, isTrue);
      setTime(300 + 240);
      controller().tick();
      expect(state().individualRecallFlag, isFalse);
    },
  );
}
