import 'package:raceday_domain/raceday_domain.dart';
import 'package:test/test.dart';

void main() {
  final t0 = DateTime.utc(2026, 6, 1, 18);
  DateTime at(int seconds) => t0.add(Duration(seconds: seconds));

  group('StartSequence (RRS 26, 5-4-1-0)', () {
    final seq = StartSequence.beginAt(t0);

    test('signal times', () {
      expect(seq.signalTime(StartSignal.warning), t0);
      expect(seq.signalTime(StartSignal.preparatory), at(60));
      expect(seq.signalTime(StartSignal.oneMinute), at(240));
      expect(seq.startTime, at(300));
    });

    test('phases and flags', () {
      expect(seq.phaseAt(at(-1)), StartPhase.pending);
      expect(seq.phaseAt(at(0)), StartPhase.warning);
      expect(seq.phaseAt(at(59)), StartPhase.warning);
      expect(seq.phaseAt(at(60)), StartPhase.preparatory);
      expect(seq.phaseAt(at(240)), StartPhase.oneMinute);
      expect(seq.phaseAt(at(300)), StartPhase.started);

      expect(seq.warningFlagUp(at(10)), isTrue);
      expect(seq.warningFlagUp(at(300)), isFalse);
      expect(seq.preparatoryFlagUp(at(59)), isFalse);
      expect(seq.preparatoryFlagUp(at(60)), isTrue);
      expect(seq.preparatoryFlagUp(at(240)), isFalse);
    });

    test('nextSignal', () {
      expect(seq.nextSignal(at(0)), StartSignal.preparatory);
      expect(seq.nextSignal(at(100)), StartSignal.oneMinute);
      expect(seq.nextSignal(at(299)), StartSignal.start);
      expect(seq.nextSignal(at(300)), isNull);
    });

    test('signalsDue fires each signal once with regular ticks', () {
      final fired = <StartSignal>[];
      for (var s = 1; s <= 310; s++) {
        fired.addAll(seq.signalsDue(after: at(s - 1), upTo: at(s)));
      }
      expect(fired, [
        StartSignal.preparatory,
        StartSignal.oneMinute,
        StartSignal.start,
      ]);
    });

    test('signalsDue still fires signals missed while ticks were skipped', () {
      // Phone locked from 0:30 to 4:30 into the sequence.
      expect(seq.signalsDue(after: at(30), upTo: at(270)), [
        StartSignal.preparatory,
        StartSignal.oneMinute,
      ]);
      expect(seq.timeToStart(at(270)), const Duration(seconds: 30));
    });

    test('alertsDue covers minute marks and the last ten seconds', () {
      final alerts = <int>[];
      for (var s = 1; s <= 300; s++) {
        alerts.addAll(seq.alertsDue(after: at(s - 1), upTo: at(s)));
      }
      expect(alerts, [240, 180, 120, 60, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1]);
    });

    test('advancedTo jumps so the signal is made now', () {
      final jumped = seq.advancedTo(StartSignal.oneMinute, at(100));
      expect(jumped.signalTime(StartSignal.oneMinute), at(100));
      expect(jumped.startTime, at(160));
      expect(jumped.timeToStart(at(100)), const Duration(minutes: 1));
    });
  });

  test('three-minute sequence', () {
    final seq = StartSequence.beginAt(
      t0,
      config: StartSequenceConfig.threeMinute,
    );
    expect(seq.signalTime(StartSignal.preparatory), at(60));
    expect(seq.signalTime(StartSignal.oneMinute), at(120));
    expect(seq.startTime, at(180));
  });

  group('individualRecallFlagDeadline (RRS 29.1)', () {
    test('four minutes after the start by default', () {
      expect(individualRecallFlagDeadline(at(0)), at(240));
    });
    test('one minute before a later start if that is earlier', () {
      expect(
        individualRecallFlagDeadline(at(0), nextStartTime: at(180)),
        at(120),
      );
      expect(
        individualRecallFlagDeadline(at(0), nextStartTime: at(600)),
        at(240),
      );
    });
  });

  group('formatRaceClock', () {
    test('counts down rounding up to the whole second', () {
      expect(formatRaceClock(const Duration(minutes: 5)), '05:00');
      expect(
        formatRaceClock(const Duration(seconds: 299, milliseconds: 200)),
        '05:00',
      );
      expect(formatRaceClock(const Duration(seconds: 10)), '00:10');
      expect(formatRaceClock(Duration.zero), '00:00');
    });
    test('counts up after the start', () {
      expect(formatRaceClock(const Duration(seconds: -65)), '+01:05');
      expect(formatRaceClock(const Duration(seconds: -3723)), '+1:02:03');
    });
  });
}
