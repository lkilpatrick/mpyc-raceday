import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/timing/application/race_results.dart';
import 'package:mpyc_raceday/features/timing/data/models/timing_models.dart';
import 'package:raceday_domain/raceday_domain.dart' show HandicapSystem;

FinishRecord finish(
  String sail,
  double elapsed, {
  LetterScore code = LetterScore.finished,
}) => FinishRecord(
  id: sail,
  raceStartId: 'rs',
  sailNumber: sail,
  finishTimestamp: DateTime.utc(2026),
  elapsedSeconds: elapsed,
  letterScore: code,
);

void main() {
  test('time-on-time ranks by corrected time and labels points', () {
    final rows = computeRaceResults(
      [
        finish('FAST', 3000),
        finish('SLOW', 3300),
        finish('X', 0, code: LetterScore.dnf),
      ],
      const [
        HandicapRating(sailNumber: 'FAST', phrfRating: 0, boatClass: 'J/111'),
        HandicapRating(sailNumber: 'SLOW', phrfRating: 200),
      ],
      system: HandicapSystem.phrfTimeOnTime,
    );
    expect(rows.map((r) => r.sailNumber), ['SLOW', 'FAST', 'X']);
    expect(rows.map((r) => r.position), [1, 2, 0]);
    expect(rows.map((r) => r.pointsLabel), ['1', '2', '4']);
    expect(rows[1].boatClass, 'J/111');
  });

  test('a rating of zero is applied, not treated as unrated', () {
    final rows = computeRaceResults(
      [finish('A', 3300)],
      const [HandicapRating(sailNumber: 'A', phrfRating: 0)],
      system: HandicapSystem.phrfTimeOnTime,
    );
    expect(rows.single.correctedSeconds, closeTo(3300 * 650 / 550, 1e-6));
  });

  test('ties show fractional points', () {
    final rows = computeRaceResults(
      [finish('A', 1000), finish('B', 1000)],
      const [],
      system: HandicapSystem.phrfTimeOnTime,
    );
    expect(rows.map((r) => r.pointsLabel), ['1.5', '1.5']);
    expect(rows.map((r) => r.position), [1, 1]);
  });
}
