import 'package:flutter/foundation.dart' show setEquals;

import '../../boat_checkin/data/models/boat_checkin.dart';
import '../../timing/data/models/timing_models.dart';

/// Compare the actual entries, not just the fleet and finish counts. Older
/// finishes may carry only a sail number, and a letter score counts too.
class ScoreSheet {
  ScoreSheet(this.checkins, this.finishes);

  final List<BoatCheckin> checkins;
  final List<FinishRecord> finishes;

  static String _sail(String number) => number.trim().toUpperCase();

  late final unscored = _unscored();

  List<BoatCheckin> _unscored() {
    final ids = {for (final f in finishes) ?f.boatCheckinId};
    final sails = {for (final f in finishes) _sail(f.sailNumber)};
    return [
      for (final c in checkins)
        if (!(c.id.isNotEmpty && ids.contains(c.id)) &&
            !sails.contains(_sail(c.sailNumber)))
          c,
    ];
  }

  bool get complete => checkins.isNotEmpty && unscored.isEmpty;

  // A confirmation belongs to one snapshot. Reordering the same rows does
  // not invalidate it, but another phone changing a result does.
  bool matches(ScoreSheet other) =>
      setEquals(_entries, other._entries) && setEquals(_scores, other._scores);

  Set<(String, String)> get _entries => {
    for (final c in checkins) (c.id, c.sailNumber),
  };
  Set<(String, String, String?, LetterScore, int, double, DateTime)>
  get _scores => {
    for (final f in finishes)
      (
        f.id,
        f.sailNumber,
        f.boatCheckinId,
        f.letterScore,
        f.position,
        f.elapsedSeconds,
        f.finishTimestamp,
      ),
  };
}
