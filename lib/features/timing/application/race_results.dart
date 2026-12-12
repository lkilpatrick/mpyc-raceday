import 'package:flutter/foundation.dart';
import 'package:raceday_domain/raceday_domain.dart';

import '../data/models/timing_models.dart';

/// One row of a scored race, ready to display, export or publish.
@immutable
class RaceResultRow {
  const RaceResultRow({
    required this.finishRecord,
    required this.boatClass,
    required this.correctedSeconds,
    required this.position,
    required this.points,
  });

  final FinishRecord finishRecord;
  final String boatClass;
  final double? correctedSeconds;

  /// Finishing place (tied boats share it); 0 for non-finishers.
  final int position;

  /// Low-point score; may be fractional when boats tie (RRS A7).
  final double points;

  String get sailNumber => finishRecord.sailNumber;
  double get elapsedSeconds => finishRecord.elapsedSeconds;
  LetterScore get letterScore => finishRecord.letterScore;

  /// Points as people write them: `3`, or `2.5` for a tie.
  String get pointsLabel => points == points.roundToDouble()
      ? points.toInt().toString()
      : points.toString();
}

/// Scores a race's finish records with the shared race engine.
///
/// Boats without a rating are scored on elapsed time. A finisher recorded
/// with no elapsed time (no start time) is scored on zero elapsed time, as
/// before; fix the start time to correct it.
List<RaceResultRow> computeRaceResults(
  List<FinishRecord> finishes,
  List<HandicapRating> ratings, {
  required HandicapSystem system,
  double? distanceNm,
}) {
  final ratingBySail = {for (final r in ratings) r.sailNumber: r};
  final recordBySail = {for (final f in finishes) f.sailNumber: f};

  final scored = scoreRace(
    [
      for (final f in finishes)
        RaceEntry(
          sailNumber: f.sailNumber,
          code: ScoreCode.values.byName(f.letterScore.name),
          elapsedSeconds: f.letterScore == LetterScore.finished
              ? f.elapsedSeconds
              : null,
          rating: ratingBySail[f.sailNumber]?.phrfRating,
        ),
    ],
    system: system,
    distanceNm: distanceNm,
  );

  return [
    for (final s in scored)
      RaceResultRow(
        finishRecord: recordBySail[s.sailNumber]!,
        boatClass: ratingBySail[s.sailNumber]?.boatClass ?? '',
        correctedSeconds: s.correctedSeconds,
        position: s.place ?? 0,
        points: s.points,
      ),
  ];
}
