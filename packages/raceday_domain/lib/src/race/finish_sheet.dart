import 'package:meta/meta.dart';

import 'scoring.dart';

/// One line on the RC finish sheet.
@immutable
class FinishLine {
  const FinishLine({
    required this.sailNumber,
    required this.recordedAt,
    this.code = ScoreCode.finished,
  });

  final String sailNumber;

  /// When the boat finished (or when the code was recorded).
  final DateTime recordedAt;
  final ScoreCode code;
}

/// The finish sheet for one start: an immutable, ordered record of finishes
/// and letter scores. Every change returns a new sheet.
@immutable
class FinishSheet {
  const FinishSheet({required this.startTime, this.lines = const []});

  /// The starting signal time; elapsed times are measured from it.
  final DateTime startTime;
  final List<FinishLine> lines;

  /// Finishers in finishing order.
  List<FinishLine> get finishers =>
      lines.where((l) => l.code.isFinish).toList()
        ..sort((a, b) => a.recordedAt.compareTo(b.recordedAt));

  /// The place the next finisher will get.
  int get nextPosition => finishers.length + 1;

  bool contains(String sailNumber) =>
      lines.any((l) => l.sailNumber == sailNumber);

  /// Finishing position of [sailNumber] (1-based), or null.
  int? positionOf(String sailNumber) {
    final i = finishers.indexWhere((l) => l.sailNumber == sailNumber);
    return i < 0 ? null : i + 1;
  }

  /// Elapsed seconds from the start to [finishedAt], never negative.
  double elapsedSeconds(DateTime finishedAt) {
    final ms = finishedAt.difference(startTime).inMilliseconds;
    return ms <= 0 ? 0 : ms / 1000;
  }

  /// Records a finish. Throws [StateError] if the boat is already on the sheet.
  FinishSheet recordFinish(String sailNumber, DateTime finishedAt) =>
      _add(FinishLine(sailNumber: sailNumber, recordedAt: finishedAt));

  /// Records a letter score such as DNF or OCS.
  FinishSheet recordCode(String sailNumber, ScoreCode code, DateTime at) {
    if (code.isFinish) {
      throw ArgumentError.value(code, 'code', 'use recordFinish');
    }
    return _add(FinishLine(sailNumber: sailNumber, recordedAt: at, code: code));
  }

  /// Removes [sailNumber] from the sheet (undo). Later finishers move up.
  FinishSheet remove(String sailNumber) => FinishSheet(
    startTime: startTime,
    lines: [
      for (final l in lines)
        if (l.sailNumber != sailNumber) l,
    ],
  );

  /// Entries ready for [scoreRace], with ratings looked up by sail number.
  /// Boats in [entrants] that are not on the sheet are scored DNC.
  List<RaceEntry> toEntries({
    Map<String, int> ratings = const {},
    Iterable<String> entrants = const [],
  }) {
    final out = <RaceEntry>[
      for (final l in lines)
        RaceEntry(
          sailNumber: l.sailNumber,
          code: l.code,
          elapsedSeconds: l.code.isFinish ? elapsedSeconds(l.recordedAt) : null,
          rating: ratings[l.sailNumber],
        ),
    ];
    for (final s in entrants) {
      if (!contains(s)) {
        out.add(
          RaceEntry(sailNumber: s, code: ScoreCode.dnc, rating: ratings[s]),
        );
      }
    }
    return out;
  }

  FinishSheet _add(FinishLine line) {
    if (contains(line.sailNumber)) {
      throw StateError('${line.sailNumber} is already on the finish sheet');
    }
    return FinishSheet(startTime: startTime, lines: [...lines, line]);
  }
}
