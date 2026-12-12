import 'package:meta/meta.dart';

/// Result codes (RRS Appendix A11). [finished] means a normal finish.
enum ScoreCode {
  finished,
  dnc, // did not come to the starting area
  dns, // did not start
  ocs, // on course side at the start and did not restart
  zfp,
  ufd,
  bfd,
  scp,
  nsc,
  dnf, // did not finish
  ret, // retired
  dsq, // disqualified
  dne,
  rdg,
  dpi,
  raf; // retired after finishing

  bool get isFinish => this == ScoreCode.finished;

  /// Codes for boats that did not come to the starting area (scored on entries).
  bool get scoredOnEntries => this == ScoreCode.dnc;
}

/// How corrected time is worked out.
enum HandicapSystem {
  /// No handicap: corrected time equals elapsed time.
  none,

  /// PHRF time-on-time: elapsed × A / (B + rating).
  phrfTimeOnTime,

  /// PHRF time-on-distance: elapsed − rating × distance (seconds per mile).
  phrfTimeOnDistance,
}

/// PHRF time-on-time corrected seconds. Default A/B are the common 650/550.
///
/// Ratings can be negative for fast boats; only `b + rating <= 0` is invalid.
double phrfTimeOnTime(
  double elapsedSeconds,
  int rating, {
  double a = 650,
  double b = 550,
}) {
  if (b + rating <= 0) {
    throw ArgumentError.value(rating, 'rating', 'B + rating must be positive');
  }
  return elapsedSeconds * (a / (b + rating));
}

/// PHRF time-on-distance corrected seconds for a course of [distanceNm].
double phrfTimeOnDistance(
  double elapsedSeconds,
  int rating,
  double distanceNm,
) => elapsedSeconds - rating * distanceNm;

/// One boat's raw result going into scoring.
@immutable
class RaceEntry {
  const RaceEntry({
    required this.sailNumber,
    this.elapsedSeconds,
    this.code = ScoreCode.finished,
    this.rating,
  }) : assert(
         code != ScoreCode.finished || elapsedSeconds != null,
         'A finished boat needs an elapsed time',
       );

  final String sailNumber;
  final double? elapsedSeconds;
  final ScoreCode code;

  /// Handicap rating (PHRF seconds per mile). Null means unrated.
  final int? rating;
}

/// One boat's scored result.
@immutable
class ScoredResult {
  const ScoredResult({
    required this.entry,
    required this.correctedSeconds,
    required this.place,
    required this.points,
  });

  final RaceEntry entry;

  /// Corrected time, or null for a non-finisher.
  final double? correctedSeconds;

  /// Finishing place (tied boats share the best place); null for non-finishers.
  final int? place;

  /// Low-point score (RRS A4), with ties averaged (A7).
  final double points;

  String get sailNumber => entry.sailNumber;
  ScoreCode get code => entry.code;
}

/// Scores one race with the RRS Appendix A low-point system.
///
/// - Finishers are ranked by corrected time; boats whose corrected times are
///   equal to the nearest [tieResolutionSeconds] are tied and share the
///   average of the places involved (A7).
/// - DNC scores entries + 1; every other code scores boats that came to the
///   starting area + 1 (A5.2, A5.3).
/// - An unrated boat in a handicap race is scored on elapsed time.
List<ScoredResult> scoreRace(
  List<RaceEntry> entries, {
  HandicapSystem system = HandicapSystem.none,
  double? distanceNm,
  double tieResolutionSeconds = 1,
}) {
  if (system == HandicapSystem.phrfTimeOnDistance && distanceNm == null) {
    throw ArgumentError('Time-on-distance scoring needs distanceNm');
  }

  double corrected(RaceEntry e) {
    final elapsed = e.elapsedSeconds!;
    final r = e.rating;
    if (r == null) return elapsed;
    return switch (system) {
      HandicapSystem.none => elapsed,
      HandicapSystem.phrfTimeOnTime => phrfTimeOnTime(elapsed, r),
      HandicapSystem.phrfTimeOnDistance => phrfTimeOnDistance(
        elapsed,
        r,
        distanceNm!,
      ),
    };
  }

  int bucket(double seconds) => (seconds / tieResolutionSeconds).round();

  final finishers = [
    for (final e in entries)
      if (e.code.isFinish) (entry: e, corrected: corrected(e)),
  ]..sort((a, b) => a.corrected.compareTo(b.corrected));

  final results = <ScoredResult>[];
  var i = 0;
  while (i < finishers.length) {
    var j = i;
    while (j + 1 < finishers.length &&
        bucket(finishers[j + 1].corrected) == bucket(finishers[i].corrected)) {
      j++;
    }
    // Places i+1 .. j+1 are tied: average them.
    final points = ((i + 1) + (j + 1)) / 2;
    for (var k = i; k <= j; k++) {
      results.add(
        ScoredResult(
          entry: finishers[k].entry,
          correctedSeconds: finishers[k].corrected,
          place: i + 1,
          points: points,
        ),
      );
    }
    i = j + 1;
  }

  final entryCount = entries.length;
  final cameToStartingArea = entries
      .where((e) => !e.code.scoredOnEntries)
      .length;
  for (final e in entries) {
    if (e.code.isFinish) continue;
    results.add(
      ScoredResult(
        entry: e,
        correctedSeconds: null,
        place: null,
        points: (e.code.scoredOnEntries ? entryCount : cameToStartingArea) + 1,
      ),
    );
  }
  return results;
}
