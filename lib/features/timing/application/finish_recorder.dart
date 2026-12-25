import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:raceday_domain/raceday_domain.dart';

import '../../../core/offline/offline_store.dart' show newRecordId;
import '../data/models/timing_models.dart';
import '../presentation/timing_providers.dart';
import 'finish_outbox.dart';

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
    final waiting = ref
        .watch(finishOutboxProvider)
        .waiting
        .where((r) => r.raceStartId == raceStartId)
        .toList();
    return _merge(saved, waiting);
  }

  /// Saved records, then finishes still waiting for signal, then ones being
  /// saved right now. A boat appears once.
  List<FinishRecord> _merge(
    List<FinishRecord> saved,
    List<FinishRecord> waiting,
  ) {
    bool savedHas(FinishRecord p) =>
        saved.any((s) => s.id == p.id || s.sailNumber == p.sailNumber);
    _pending.removeWhere(savedHas);
    final out = [...saved];
    for (final r in [...waiting, ..._pending]) {
      if (out.any((o) => o.id == r.id || o.sailNumber == r.sailNumber)) {
        continue;
      }
      out.add(r);
    }
    return out;
  }

  /// True while [record] is kept on the phone, waiting for signal.
  bool isWaiting(FinishRecord record) =>
      ref.read(finishOutboxProvider.notifier).contains(record.id);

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
  ///
  /// A finish still waiting for signal is simply dropped from the phone.
  Future<void> undo(FinishRecord record) async {
    final repo = ref.read(timingRepositoryProvider);
    final outbox = ref.read(finishOutboxProvider.notifier);
    final later = [
      for (final r in state)
        if (r.id != record.id &&
            record.letterScore == LetterScore.finished &&
            r.letterScore == LetterScore.finished &&
            r.position > record.position)
          r.copyWith(position: r.position - 1),
    ];
    _pending.removeWhere((p) => p.id == record.id);
    if (outbox.contains(record.id)) {
      await outbox.remove(record.id);
    } else {
      await repo.deleteFinishRecord(record.id);
    }
    for (final r in later) {
      if (outbox.contains(r.id)) {
        await outbox.replace(r);
      } else {
        await repo.updateFinishRecord(r);
      }
    }
  }

  Future<FinishRecord> _save(FinishRecord record) async {
    final link = ref.keepAlive();
    try {
      final outbox = ref.read(finishOutboxProvider.notifier);
      await outbox.ready();
      final start = _start;
      if (start != null && start.isVoid) throw RaceClosedException(start);
      if (contains(record.sailNumber)) {
        throw DuplicateFinishException(record.sailNumber);
      }
      final withId = record.copyWith(
        id: newRecordId(),
        position: record.letterScore == LetterScore.finished ? nextPosition : 0,
      );
      _pending.add(withId);
      state = [...state, withId];
      try {
        final saved = await outbox.submit(withId);
        // Offline records are now owned by the outbox alone. Keeping a
        // second optimistic copy here would resurrect an undo or refusal.
        if (outbox.contains(withId.id)) {
          _pending.removeWhere((p) => p.id == withId.id);
        }
        return saved;
      } catch (_) {
        _pending.removeWhere((p) => p.id == withId.id);
        state = state.where((r) => r.id != withId.id).toList();
        rethrow;
      }
    } finally {
      link.close();
    }
  }
}

final finishRecorderProvider = NotifierProvider.autoDispose
    .family<FinishRecorder, List<FinishRecord>, String>(FinishRecorder.new);
