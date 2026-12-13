import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/timing/domain/horn_detector.dart';

void main() {
  final t0 = DateTime(2026, 12, 13, 10);
  DateTime at(int ms) => t0.add(Duration(milliseconds: ms));

  group('HornDetector', () {
    test('default threshold is reachable on the noise_meter scale', () {
      expect(
        HornDetector.defaultThresholdDb,
        lessThan(HornDetector.fullScaleDb),
      );
    });

    test('fires once on a sustained loud blast', () {
      final d = HornDetector();
      expect(d.add(86, at(0)), isFalse);
      expect(d.add(87, at(150)), isFalse);
      expect(d.add(88, at(300)), isTrue);
      expect(d.detected, isTrue);
      expect(d.add(88, at(450)), isFalse);
    });

    test('ignores a short bang', () {
      final d = HornDetector();
      expect(d.add(90, at(0)), isFalse);
      expect(d.add(55, at(100)), isFalse);
      expect(d.add(90, at(200)), isFalse);
      expect(d.add(90, at(400)), isFalse);
      expect(d.detected, isFalse);
    });

    test('ignores speech-level input', () {
      final d = HornDetector();
      for (var ms = 0; ms < 5000; ms += 100) {
        expect(d.add(62, at(ms)), isFalse);
      }
    });

    test('treats silence and NaN as zero', () {
      expect(HornDetector.sanitize(double.negativeInfinity), 0);
      expect(HornDetector.sanitize(double.nan), 0);
      expect(HornDetector.meterFraction(double.negativeInfinity), 0);
      expect(HornDetector.meterFraction(120), 1);
      final d = HornDetector();
      expect(d.add(double.negativeInfinity, at(0)), isFalse);
    });

    test('reset allows another detection', () {
      final d = HornDetector()
        ..add(88, at(0))
        ..add(88, at(300));
      expect(d.detected, isTrue);
      d.reset();
      expect(d.detected, isFalse);
      expect(d.add(88, at(1000)), isFalse);
      expect(d.add(88, at(1300)), isTrue);
    });
  });
}
