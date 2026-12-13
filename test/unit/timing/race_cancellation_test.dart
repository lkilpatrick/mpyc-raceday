import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/clock.dart';
import 'package:mpyc_raceday/features/courses/data/models/fleet_broadcast.dart';
import 'package:mpyc_raceday/features/rc_race/data/models/race_session.dart';
import 'package:mpyc_raceday/features/timing/application/finish_recorder.dart';
import 'package:mpyc_raceday/features/timing/application/start_sequence_controller.dart';
import 'package:mpyc_raceday/features/timing/presentation/timing_providers.dart';
import 'package:raceday_domain/raceday_domain.dart';

import '../../helpers/race_control_fakes.dart';
import '../../helpers/timing_fakes.dart';

/// Start sequence + race session together: abandon, postpone and general
/// recall at every stage, from this phone and from another one.
void main() {
  late DateTime now;
  late FakeTimingRepository repo;
  late FakeSignals signals;
  late RecordingEffects effects;
  late FakeRcRaceRepository sessions;
  late FakeBroadcasts broadcasts;
  late FakeDemoFleet demo;
  late ProviderContainer container;
  const eventId = 'evt-1';

  final t0 = DateTime.utc(2026, 6, 1, 18);

  StartSequenceController controller() =>
      container.read(startSequenceControllerProvider(eventId).notifier);
  StartSequenceState state() =>
      container.read(startSequenceControllerProvider(eventId));

  /// Runs the clock to [seconds] after t0, one tick a second.
  Future<void> runTo(int seconds) async {
    final from = now.difference(t0).inSeconds;
    for (var s = from + 1; s <= seconds; s++) {
      now = t0.add(Duration(seconds: s));
      controller().tick();
    }
    await pumpEventQueue();
  }

  Future<void> settle() async {
    await pumpEventQueue();
    await controller().pendingWrites;
    await pumpEventQueue();
  }

  void build({RaceSession? session}) {
    sessions = FakeRcRaceRepository(session ?? testSession());
    container = ProviderContainer(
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
    );
    container.listen(startSequenceControllerProvider(eventId), (_, _) {});
  }

  setUp(() async {
    now = t0;
    repo = FakeTimingRepository();
    signals = FakeSignals(() => now);
    effects = RecordingEffects();
    broadcasts = FakeBroadcasts();
    demo = FakeDemoFleet();
    build();
    await pumpEventQueue(); // session status loads
  });

  tearDown(() => container.dispose());

  Future<void> startAndRunPastGun({int extra = 10}) async {
    await controller().begin();
    await runTo(300 + extra);
    await settle();
  }

  List<BroadcastType> sentTypes() => broadcasts.sent.map((b) => b.type).toList();

  group('the gun', () {
    test('publishes the start with its race start record and method', () async {
      await controller().begin(method: 'horn');
      await runTo(301);
      await settle();
      expect(sessions.session.status, RaceSessionStatus.running);
      expect(sessions.session.raceStartId, 'rs-1');
      expect(sessions.session.startMethod, 'horn');
      expect(sessions.session.startTime, t0.add(const Duration(minutes: 5)));
      expect(demo.started, isEmpty, reason: 'not a demo race');
    });

    test('starts the demo fleet only for a demo race', () async {
      container.dispose();
      build(session: testSession(isDemo: true));
      await pumpEventQueue();
      await startAndRunPastGun();
      expect(demo.started, [eventId]);
    });

    test('starting twice quickly runs one sequence', () async {
      await Future.wait([controller().begin(), controller().begin()]);
      await settle();
      expect(signals.fired, ['warning']);
      expect(repo.created, hasLength(1));
    });

    test('cannot start a race that is abandoned or finalized', () async {
      for (final status in [
        RaceSessionStatus.abandoned,
        RaceSessionStatus.finalized,
      ]) {
        sessions.setRemotely(testSession(status: status));
        await pumpEventQueue();
        await controller().begin();
        expect(state().isIdle, isTrue, reason: status.name);
      }
      expect(signals.fired, isEmpty);
      expect(repo.created, isEmpty);
    });
  });

  group('abandon (N)', () {
    test('during the countdown stops every later signal', () async {
      await controller().begin();
      await runTo(90); // prep is up
      controller().abandon(reason: 'Too little wind');
      await settle();

      expect(state().isIdle, isTrue);
      await runTo(400); // well past where the gun would have been
      expect(signals.fired, ['warning', 'prep']);
      expect(effects.signals, [StartSignal.warning, StartSignal.preparatory]);
      expect(effects.horns, [3]);
    });

    test('during the countdown cancels the race for everyone', () async {
      await controller().begin();
      await runTo(90);
      controller().abandon(reason: 'Too little wind');
      await settle();

      expect(sessions.session.status, RaceSessionStatus.abandoned);
      expect(sessions.session.abandonedReason, 'Too little wind');
      expect(repo.updates.last.isAbandoned, isTrue);
      expect(sentTypes(), [BroadcastType.abandonTooLittleWind]);
      expect(broadcasts.sent.single.message, contains('Too little wind'));
      expect(demo.stops, greaterThan(0));
    });

    test('after the start stops the race clock, finishes and demo fleet', () async {
      container.dispose();
      build(session: testSession(isDemo: true));
      await pumpEventQueue();
      await startAndRunPastGun();
      expect(sessions.session.status, RaceSessionStatus.running);
      expect(demo.running, isTrue);

      controller().abandon(reason: 'Safety concern');
      await settle();

      expect(state().isIdle, isTrue);
      expect(state().isStarted, isFalse);
      expect(sessions.session.status, RaceSessionStatus.abandoned);
      expect(demo.running, isFalse);
      expect(repo.starts['rs-1']!.isAbandoned, isTrue);

      // Finishes are refused for the abandoned start.
      final sub = container.listen(finishRecorderProvider('rs-1'), (_, _) {});
      await pumpEventQueue();
      expect(
        () => container
            .read(finishRecorderProvider('rs-1').notifier)
            .recordFinish(sailNumber: '101', finishedAt: now),
        throwsA(isA<RaceClosedException>()),
      );
      expect(repo.finishes, isEmpty);
      sub.close();
    });

    test('before the race start is saved still marks that start', () async {
      repo.holdCreate = Completer<void>();
      await controller().begin();
      await runTo(20);
      controller().abandon(reason: 'Other');
      await pumpEventQueue();
      expect(repo.created, isEmpty);

      repo.holdCreate!.complete();
      await settle();
      expect(repo.updates.last.isAbandoned, isTrue);
      expect(sessions.session.status, RaceSessionStatus.abandoned);
    });

    test('a slow start publish never sets an abandoned race running', () async {
      sessions.holdMarkStarted = Completer<void>();
      await controller().begin();
      await runTo(301); // gun: the start publish is in flight
      controller().abandon(reason: 'Shifting wind');
      await pumpEventQueue();
      sessions.holdMarkStarted!.complete();
      await settle();
      expect(sessions.session.status, RaceSessionStatus.abandoned);
      expect(
        sessions.calls.indexOf('markStarted:rs-1'),
        lessThan(sessions.calls.indexOf('abandon:Shifting wind')),
      );
    });

    test('abandoned on another phone halts this sequence silently', () async {
      await controller().begin();
      await runTo(120);
      sessions.setRemotely(testSession(status: RaceSessionStatus.abandoned));
      await pumpEventQueue();

      expect(state().isIdle, isTrue);
      await runTo(400);
      expect(signals.fired, ['warning', 'prep']);
      expect(effects.horns, isEmpty, reason: 'the other phone made the N');
      expect(broadcasts.sent, isEmpty, reason: 'the other phone told the fleet');
    });

    test('reset on another phone halts the sequence', () async {
      await controller().begin();
      await runTo(30);
      sessions.setRemotely(testSession(status: RaceSessionStatus.setup));
      await pumpEventQueue();
      expect(state().isIdle, isTrue);
      await runTo(400);
      expect(signals.fired, ['warning']);
    });

    test('finalized on another phone halts the sequence', () async {
      await controller().begin();
      await runTo(30);
      sessions.setRemotely(testSession(status: RaceSessionStatus.finalized));
      await pumpEventQueue();
      expect(state().isIdle, isTrue);
    });

    test('twice sends one broadcast and one abandon', () async {
      await controller().begin();
      await runTo(30);
      controller().abandon(reason: 'Other');
      controller().abandon(reason: 'Other');
      await settle();
      expect(sessions.calls.where((c) => c.startsWith('abandon')), hasLength(1));
      expect(broadcasts.sent, hasLength(1));
    });

    test('with no sequence running (after AP) still abandons', () async {
      await controller().begin();
      await runTo(30);
      await controller().postpone();
      await settle();
      controller().abandon(reason: 'Too much wind');
      await settle();
      expect(sessions.session.status, RaceSessionStatus.abandoned);
      expect(sentTypes(), [
        BroadcastType.postponement,
        BroadcastType.abandonTooMuchWind,
      ]);
      expect(effects.horns, [2, 3]);
    });

    test('a new sequence cannot start until the abandon is undone', () async {
      await controller().begin();
      await runTo(30);
      controller().abandon(reason: 'Other');
      await settle();
      await controller().begin();
      expect(state().isIdle, isTrue);
      expect(signals.fired, ['warning']);
    });
  });

  group('postpone (AP)', () {
    test('during the countdown stops signals and tells the fleet', () async {
      await controller().begin();
      await runTo(150);
      await controller().postpone();
      await settle();

      expect(state().isIdle, isTrue);
      await runTo(400);
      expect(signals.fired, ['warning', 'prep', 'postpone']);
      expect(repo.updates.last.isPostponed, isTrue);
      expect(sentTypes(), [BroadcastType.postponement]);
      expect(effects.horns, [2]);
      expect(sessions.session.status, RaceSessionStatus.startPending);
      expect(sessions.calls, isNot(contains('clearStart')));
    });

    test('then resume: the new sequence publishes the new start', () async {
      await controller().begin();
      await runTo(100);
      await controller().postpone();
      await settle();

      now = t0.add(const Duration(minutes: 20));
      final restart = now;
      await controller().begin();
      await runTo(20 * 60 + 301);
      await settle();

      expect(repo.created.map((s) => s.id), ['rs-1', 'rs-2']);
      expect(repo.starts['rs-1']!.isPostponed, isTrue);
      expect(repo.starts['rs-2']!.isVoid, isFalse);
      expect(sessions.session.status, RaceSessionStatus.running);
      expect(sessions.session.raceStartId, 'rs-2');
      expect(
        sessions.session.startTime,
        restart.add(const Duration(minutes: 5)),
      );
    });

    test('after the gun takes the start back for every mode', () async {
      container.dispose();
      build(session: testSession(isDemo: true));
      await pumpEventQueue();
      await startAndRunPastGun();
      await controller().postpone();
      await settle();

      expect(sessions.session.status, RaceSessionStatus.startPending);
      expect(sessions.session.startTime, isNull);
      expect(sessions.session.raceStartId, isNull);
      expect(demo.running, isFalse);
    });

    test('while idle does nothing', () async {
      await controller().postpone();
      await settle();
      expect(signals.fired, isEmpty);
      expect(broadcasts.sent, isEmpty);
      expect(effects.horns, isEmpty);
    });
  });

  group('general recall', () {
    test('after the gun stops the race clock and the demo fleet', () async {
      container.dispose();
      build(session: testSession(isDemo: true));
      await pumpEventQueue();
      await startAndRunPastGun(extra: 5);
      await controller().generalRecall();
      await settle();

      expect(state().isIdle, isTrue);
      expect(repo.starts['rs-1']!.isGeneralRecall, isTrue);
      expect(sessions.session.status, RaceSessionStatus.startPending);
      expect(sessions.session.startTime, isNull);
      expect(demo.running, isFalse);
      expect(sentTypes(), [BroadcastType.generalRecall]);
    });

    test('then a new start runs a fresh race start', () async {
      await startAndRunPastGun(extra: 5);
      await controller().generalRecall();
      await settle();
      await controller().begin();
      await runTo(305 + 301);
      await settle();
      expect(sessions.session.raceStartId, 'rs-2');
      expect(sessions.session.status, RaceSessionStatus.running);
    });

    test('pressed twice makes one recall', () async {
      await startAndRunPastGun(extra: 5);
      await Future.wait([
        controller().generalRecall(),
        controller().generalRecall(),
      ]);
      await settle();
      expect(signals.fired.where((s) => s == 'generalRecall'), hasLength(1));
      expect(broadcasts.sent, hasLength(1));
    });

    test('while idle does nothing', () async {
      await controller().generalRecall();
      await settle();
      expect(signals.fired, isEmpty);
      expect(broadcasts.sent, isEmpty);
    });
  });

  test('individual recall does not stop the race', () async {
    await startAndRunPastGun();
    await controller().individualRecall();
    expect(state().isStarted, isTrue);
    expect(state().individualRecallFlag, isTrue);
    expect(sessions.session.status, RaceSessionStatus.running);
  });

  test('advance then abandon makes no further signals', () async {
    await controller().begin();
    controller().advanceToNextSignal(); // prep now
    await pumpEventQueue();
    controller().abandon();
    await settle();
    await runTo(400);
    expect(signals.fired, ['warning', 'prep']);
    expect(sessions.session.status, RaceSessionStatus.abandoned);
    expect(sentTypes(), [BroadcastType.abandonment]);
  });
}
