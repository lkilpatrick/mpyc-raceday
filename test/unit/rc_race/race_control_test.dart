import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/courses/data/models/fleet_broadcast.dart';
import 'package:mpyc_raceday/features/rc_race/application/race_control.dart';
import 'package:mpyc_raceday/features/rc_race/data/models/race_session.dart';
import 'package:mpyc_raceday/features/timing/data/models/timing_models.dart';

import '../../helpers/race_control_fakes.dart';
import '../../helpers/timing_fakes.dart';

/// Abandon, undo and reset from the RC race flow (Racing and Scoring
/// steps, Review), where no start sequence is running.
void main() {
  late FakeRcRaceRepository sessions;
  late FakeTimingRepository timing;
  late FakeBroadcasts broadcasts;
  late FakeDemoFleet demo;
  late RaceControl control;
  final gun = DateTime.utc(2026, 6, 1, 18, 5);

  RaceControl make(RaceSession session) {
    sessions = FakeRcRaceRepository(session);
    return control = RaceControl(
      sessions: sessions,
      timing: timing,
      broadcasts: broadcasts,
      demo: demo,
      clock: () => gun,
    );
  }

  Future<String> savedStart({DateTime? startTime}) async {
    final s = await timing.createRaceStart(
      RaceStart(
        id: '',
        eventId: 'evt-1',
        raceNumber: 1,
        className: 'Fleet',
        startTime: startTime,
      ),
    );
    return s.id;
  }

  setUp(() {
    timing = FakeTimingRepository();
    broadcasts = FakeBroadcasts();
    demo = FakeDemoFleet();
  });

  group('abandon from the race flow', () {
    test('while racing: session abandoned, start closed, fleet told', () async {
      final id = await savedStart(startTime: gun);
      make(
        testSession(
          status: RaceSessionStatus.running,
          raceStartId: id,
          startTime: gun,
          isDemo: true,
        ),
      );
      demo.start('evt-1');

      await control.abandon('evt-1', reason: 'Lightning');

      expect(sessions.session.status, RaceSessionStatus.abandoned);
      expect(sessions.session.abandonedReason, 'Lightning');
      expect(timing.starts[id]!.isAbandoned, isTrue);
      expect(demo.running, isFalse);
      expect(broadcasts.sent.single.type, BroadcastType.abandonment);
      expect(broadcasts.sent.single.message, contains('Lightning'));
      expect(broadcasts.sent.single.target, BroadcastTarget.everyone);
    });

    test('while scoring keeps the finishes but closes the start', () async {
      final id = await savedStart(startTime: gun);
      make(
        testSession(
          status: RaceSessionStatus.scoring,
          raceStartId: id,
          startTime: gun,
        ),
      );
      await control.abandon('evt-1');
      expect(sessions.session.status, RaceSessionStatus.abandoned);
      expect(timing.starts[id]!.isVoid, isTrue);
      expect(broadcasts.sent.single.message, isNot(contains('Reason')));
    });

    test('marks both the given start and the session start', () async {
      final a = await savedStart();
      final b = await savedStart();
      make(testSession(status: RaceSessionStatus.running, raceStartId: a));
      await control.abandon('evt-1', raceStartId: b);
      expect(timing.starts[a]!.isAbandoned, isTrue);
      expect(timing.starts[b]!.isAbandoned, isTrue);
    });

    test('with no race start at all still abandons', () async {
      make(testSession(status: RaceSessionStatus.checkinOpen));
      await control.abandon('evt-1', reason: 'Too much wind');
      expect(sessions.session.status, RaceSessionStatus.abandoned);
      expect(timing.updates, isEmpty);
      expect(broadcasts.sent.single.type, BroadcastType.abandonTooMuchWind);
    });

    test('a second abandon (another phone) changes nothing', () async {
      make(testSession(status: RaceSessionStatus.abandoned));
      await control.abandon('evt-1', reason: 'Other');
      expect(sessions.calls, isEmpty);
      expect(broadcasts.sent, isEmpty);
      expect(demo.stops, 1, reason: 'the demo fleet still stops');
    });

    test('refuses a finalized race', () async {
      make(testSession(status: RaceSessionStatus.finalized));
      await expectLater(
        control.abandon('evt-1'),
        throwsA(isA<RaceFinalizedException>()),
      );
      expect(sessions.session.status, RaceSessionStatus.finalized);
      expect(broadcasts.sent, isEmpty);
    });
  });

  group('undo abandon', () {
    test('after the gun goes back to scoring and reopens finishes', () async {
      final id = await savedStart(startTime: gun);
      make(
        testSession(
          status: RaceSessionStatus.running,
          raceStartId: id,
          startTime: gun,
        ),
      );
      await control.abandon('evt-1');
      await control.undoAbandon(sessions.session);
      expect(sessions.session.status, RaceSessionStatus.scoring);
      expect(sessions.session.abandonedReason, isNull);
      expect(timing.starts[id]!.isAbandoned, isFalse);
    });

    test('before the gun goes back to start pending', () async {
      make(testSession(status: RaceSessionStatus.startPending));
      await control.abandon('evt-1');
      expect(
        RaceControl.resumeStatusFor(sessions.session),
        RaceSessionStatus.startPending,
      );
      await control.undoAbandon(sessions.session);
      expect(sessions.session.status, RaceSessionStatus.startPending);
    });

    test('to a step the RC picked', () async {
      make(testSession(status: RaceSessionStatus.running, startTime: gun));
      await control.abandon('evt-1');
      await control.undoAbandon(
        sessions.session,
        restoreTo: RaceSessionStatus.checkinOpen,
      );
      expect(sessions.session.status, RaceSessionStatus.checkinOpen);
    });

    test('does nothing to a race that is not abandoned', () async {
      make(testSession(status: RaceSessionStatus.running));
      await control.undoAbandon(sessions.session);
      expect(sessions.calls, isEmpty);
    });
  });

  group('starts', () {
    for (final status in [
      RaceSessionStatus.abandoned,
      RaceSessionStatus.scoring,
      RaceSessionStatus.review,
      RaceSessionStatus.finalized,
    ]) {
      test('never reopen a race that is ${status.name}', () async {
        make(testSession(status: status, isDemo: true));
        await control.started(
          'evt-1',
          raceStartId: 'rs-9',
          startTime: gun,
          method: 'manual',
        );
        expect(sessions.session.status, status);
        expect(demo.started, isEmpty);
      });
    }

    test('undoing the start from racing clears the race clock', () async {
      make(
        testSession(
          status: RaceSessionStatus.running,
          raceStartId: 'rs-1',
          startTime: gun,
          isDemo: true,
        ),
      );
      await control.undoStart('evt-1');
      expect(sessions.session.status, RaceSessionStatus.startPending);
      expect(sessions.session.startTime, isNull);
      expect(demo.stops, 1);
    });

    test('reset stops the demo fleet and goes back to setup', () async {
      make(testSession(status: RaceSessionStatus.abandoned, isDemo: true));
      await control.reset('evt-1');
      expect(sessions.session.status, RaceSessionStatus.setup);
      expect(demo.stops, 1);
    });
  });

  test('abandon reasons pick the broadcast type', () {
    expect(abandonBroadcastType('Too much wind'), BroadcastType.abandonTooMuchWind);
    expect(
      abandonBroadcastType('Too little wind'),
      BroadcastType.abandonTooLittleWind,
    );
    expect(abandonBroadcastType('Shifting wind'), BroadcastType.abandonment);
    expect(abandonBroadcastType(''), BroadcastType.abandonment);
  });

  group('cancel and reset', () {
    test('a running race is abandoned first, then reset', () async {
      final id = await savedStart(startTime: gun);
      make(
        testSession(
          status: RaceSessionStatus.running,
          raceStartId: id,
          startTime: gun,
        ),
      );
      await control.cancelAndReset(sessions.session);
      expect(sessions.calls, [
        'abandon:${RaceControl.cancelReason}',
        'reset',
      ]);
      expect(sessions.session.status, RaceSessionStatus.setup);
      expect(sessions.session.startTime, isNull);
      expect(broadcasts.sent.single.type, BroadcastType.abandonment);
      expect(demo.reseeded, isEmpty);
    });

    for (final status in [
      RaceSessionStatus.setup,
      RaceSessionStatus.abandoned,
      RaceSessionStatus.finalized,
    ]) {
      test('a ${status.name} race is reset without a new abandon', () async {
        make(testSession(status: status));
        await control.cancelAndReset(sessions.session);
        expect(sessions.calls, ['reset']);
        expect(broadcasts.sent, isEmpty);
        expect(sessions.session.status, RaceSessionStatus.setup);
      });
    }

    test('can clear check-ins too', () async {
      make(testSession(status: RaceSessionStatus.checkinOpen));
      await control.cancelAndReset(sessions.session, clearCheckins: true);
      expect(sessions.calls.last, 'reset+checkins');
    });

    test('a demo race stops its fleet and gets fresh sample boats', () async {
      make(
        testSession(
          status: RaceSessionStatus.scoring,
          isDemo: true,
          startTime: gun,
        ),
      );
      demo.start('evt-1');
      await control.cancelAndReset(sessions.session);
      expect(demo.running, isFalse);
      expect(sessions.calls.last, 'reset+checkins');
      expect(demo.reseeded, ['evt-1']);
    });
  });
}
