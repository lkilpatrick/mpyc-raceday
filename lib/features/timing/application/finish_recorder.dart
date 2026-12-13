import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:raceday_domain/raceday_domain.dart';

import '../data/models/timing_models.dart';
import '../presentation/timing_providers.dart';

/// The position the next finisher gets, given a start's records.
int nextPositionOf(List<FinishRecord> records) =>
    records.where((r) => r.letterScore == LetterScore.finished).length + 1;

/// Thrown when a boat is recorded twice for the same start.
class DuplicateFinishException implements Exception {
  DuplicateFinishException(this.sailNumber);
  final String sailNumber;
  @override
  String toString() => '$sailNumber is already on the finish sheet';
}

/// Thrown when a finish is recorded for a start that was recalled,
/// postponed or abandoned.
class RaceClosedException implements Exception {
  RaceClosedException(this.start);
  final RaceStart start;

  String get reason => start.isAbandoned
      ? 'abandoned'
      : start.isPostponed
      ? 'postponed'
      : 'recalled';

  @override
  String toString() => 'This race was $reason: finishes are closed';
}

/// Records finishes and letter scores for one race start.
///
/// Positions come from the finish records already saved for the start (plus
/// any still being saved), not from a counter in a screen, so they stay
/// right when the screen is reopened or two screens record at once.
class FinishRecorder extends Notifier<List<FinishRecord>> {
  FinishRecorder(this.raceStartId);

  final String raceStartId;
  final _pending = <FinishRecord>[];
  RaceStart? _start;

  /// The start as last seen: once it is recalled, postponed or abandoned
  /// no finish is taken (the database refuses them too).
  bool get isClosed => _start?.isVoid ?? false;

  @override
  List<FinishRecord> build() {
    if (raceStartId.isNotEmpty) {
      _start = ref.watch(raceStartByIdProvider(raceStartId)).value;
    }
    final saved = ref.watch(finishRecordsProvider(raceStartId)).value ?? [];
    _pending.removeWhere((p) => saved.any((s) => s.sailNumber == p.sailNumber));
    return [...saved, ..._pending];
  }

  /// The position the next finisher will get.
  int get nextPosition => nextPositionOf(state);

  bool contains(String sailNumber) =>
      state.any((r) => r.sailNumber == sailNumber);

  /// Records a finish at [finishedAt]. Elapsed time is measured from
  /// [startTime]; without one it is recorded as zero, to be fixed later.
  Future<FinishRecord> recordFinish({
    required String sailNumber,
    required DateTime finishedAt,
    DateTime? startTime,
    String boatName = '',
    String? boatCheckinId,
  }) {
    final elapsed = startTime == null
        ? 0.0
        : FinishSheet(startTime: startTime).elapsedSeconds(finishedAt);
    return _save(
      FinishRecord(
        id: '',
        raceStartId: raceStartId,
        boatCheckinId: boatCheckinId,
        sailNumber: sailNumber,
        boatName: boatName,
        finishTimestamp: finishedAt,
        elapsedSeconds: elapsed,
        position: nextPosition,
      ),
    );
  }

  /// Records a letter score (DNF, DNS, OCS, ...).
  Future<FinishRecord> recordCode({
    required String sailNumber,
    required LetterScore code,
    required DateTime at,
    String boatName = '',
    String? boatCheckinId,
  }) {
    assert(code != LetterScore.finished, 'use recordFinish');
    return _save(
      FinishRecord(
        id: '',
        raceStartId: raceStartId,
        boatCheckinId: boatCheckinId,
        sailNumber: sailNumber,
        boatName: boatName,
        finishTimestamp: at,
        elapsedSeconds: 0,
        letterScore: code,
        position: 0,
      ),
    );
  }

  /// Removes [record]; finishers after it move up one place.
  Future<void> undo(FinishRecord record) async {
    final repo = ref.read(timingRepositoryProvider);
    await repo.deleteFinishRecord(record.id);
    if (record.letterScore != LetterScore.finished) return;
    for (final r in state) {
      if (r.id != record.id &&
          r.letterScore == LetterScore.finished &&
          r.position > record.position) {
        await repo.updateFinishRecord(r.copyWith(position: r.position - 1));
      }
    }
  }

  Future<FinishRecord> _save(FinishRecord record) async {
    final start = _start;
    if (start != null && start.isVoid) throw RaceClosedException(start);
    if (contains(record.sailNumber)) {
      throw DuplicateFinishException(record.sailNumber);
    }
    _pending.add(record);
    state = [...state, record];
    return ref.read(timingRepositoryProvider).recordFinish(record);
  }
}

final finishRecorderProvider = NotifierProvider.autoDispose
    .family<FinishRecorder, List<FinishRecord>, String>(FinishRecorder.new);
