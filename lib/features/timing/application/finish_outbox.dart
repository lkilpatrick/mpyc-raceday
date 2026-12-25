import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/offline/offline_store.dart';
import '../data/models/timing_models.dart';
import '../presentation/timing_providers.dart';

/// A finish the server refused when it was finally sent.
class FinishRejection {
  const FinishRejection(this.record, this.error);
  final FinishRecord record;
  final Object error;

  @override
  String toString() =>
      '${record.sailNumber} could not be saved, so put it on the paper sheet';
}

Map<String, Object?> finishToJson(FinishRecord r) => {
  'id': r.id,
  'raceStartId': r.raceStartId,
  'boatCheckinId': r.boatCheckinId,
  'sailNumber': r.sailNumber,
  'boatName': r.boatName,
  'finishTimestamp': r.finishTimestamp.toUtc().toIso8601String(),
  'elapsedSeconds': r.elapsedSeconds,
  'correctedSeconds': r.correctedSeconds,
  'letterScore': r.letterScore.name,
  'position': r.position,
  'adjustmentNote': r.adjustmentNote,
};

FinishRecord? finishFromJson(Object? json) {
  if (json is! Map) return null;
  try {
    return FinishRecord(
      id: json['id'] as String,
      raceStartId: json['raceStartId'] as String,
      boatCheckinId: json['boatCheckinId'] as String?,
      sailNumber: json['sailNumber'] as String,
      boatName: (json['boatName'] as String?) ?? '',
      finishTimestamp: DateTime.parse(json['finishTimestamp'] as String),
      elapsedSeconds: (json['elapsedSeconds'] as num).toDouble(),
      correctedSeconds: (json['correctedSeconds'] as num?)?.toDouble(),
      letterScore: LetterScore.values.byName(json['letterScore'] as String),
      position: (json['position'] as num).toInt(),
      adjustmentNote: json['adjustmentNote'] as String?,
    );
  } catch (_) {
    return null;
  }
}

/// Refused finishes need a decision by the committee. Keep them separate
/// from automatic retries and retain the original times across restarts.
class FinishQueue {
  const FinishQueue({
    this.waiting = const [],
    this.rejected = const [],
    this.storageFailed = false,
  });

  final List<FinishRecord> waiting;
  final List<FinishRecord> rejected;
  final bool storageFailed;

  List<FinishRecord> rejectedFor(String startId) =>
      rejected.where((r) => r.raceStartId == startId).toList();
}

/// Finishes and letter scores taken without signal, kept on the phone and
/// sent when the connection comes back.
///
/// Each record already carries its final id, so sending one twice (a reply
/// lost on the way back) updates the same row instead of adding another.
class FinishOutbox extends Notifier<FinishQueue> {
  static const storeKey = 'raceday.finish_outbox.v1';

  final _rejections = StreamController<FinishRejection>.broadcast();
  Future<void>? _loaded;
  Future<int>? _flushing;

  /// Finishes the server refused when they were sent later.
  Stream<FinishRejection> get rejections => _rejections.stream;

  @override
  FinishQueue build() {
    ref.onDispose(_rejections.close);
    _loaded = _load();
    return const FinishQueue();
  }

  OfflineStore get _store => ref.read(offlineStoreProvider);

  Future<void> _load() async {
    Object? raw;
    try {
      raw = await _store.read(storeKey);
    } catch (_) {
      return; // nothing kept (or no storage): start empty
    }
    if (raw is! List) return;
    final waiting = <FinishRecord>[];
    final rejected = <FinishRecord>[];
    for (final item in raw) {
      // Original v1 entries were bare records. A nested entry is never
      // mistaken for an automatic retry by an older app.
      if (item is Map && item.containsKey('rejected')) {
        final record = finishFromJson(item['rejected']);
        if (record != null) rejected.add(record);
      } else {
        final record = finishFromJson(item);
        if (record != null) waiting.add(record);
      }
    }
    if (ref.mounted) state = FinishQueue(waiting: waiting, rejected: rejected);
  }

  Future<void> _writes = Future.value();

  Future<void> _persist() {
    // Overlapping taps and background retries must reach disk in order.
    final store = _store;
    final rows = [
      for (final r in state.waiting) finishToJson(r),
      for (final r in state.rejected) {'rejected': finishToJson(r)},
    ];
    return _writes = _writes.then((_) async {
      try {
        await store.write(storeKey, rows);
      } catch (_) {
        if (!ref.mounted) return;
        state = FinishQueue(
          waiting: state.waiting,
          rejected: state.rejected,
          storageFailed: true,
        );
        return;
      }
      if (ref.mounted && state.storageFailed) {
        state = FinishQueue(waiting: state.waiting, rejected: state.rejected);
      }
    });
  }

  /// Waits until finishes kept from an earlier session are loaded.
  Future<void> ready() => _loaded ?? Future.value();

  bool contains(String id) => state.waiting.any((r) => r.id == id);

  List<FinishRecord> forStart(String raceStartId) =>
      state.waiting.where((r) => r.raceStartId == raceStartId).toList();

  Future<void> add(FinishRecord record) async {
    await ready();
    state = FinishQueue(
      waiting: [...state.waiting.where((r) => r.id != record.id), record],
      rejected: state.rejected.where((r) => r.id != record.id).toList(),
    );
    await _persist();
  }

  /// Replaces a waiting record (a position moved after an undo).
  Future<void> replace(FinishRecord record) async {
    await ready();
    if (!contains(record.id)) return;
    state = FinishQueue(
      waiting: [for (final r in state.waiting) r.id == record.id ? record : r],
      rejected: state.rejected,
    );
    await _persist();
  }

  Future<void> remove(String id) async {
    await ready();
    state = FinishQueue(
      waiting: state.waiting.where((r) => r.id != id).toList(),
      rejected: state.rejected.where((r) => r.id != id).toList(),
    );
    await _persist();
  }

  final _saving = <String>{};

  /// Save locally before starting the network request. A phone losing power
  /// during the timeout must have the same recovery path as an offline one.
  Future<FinishRecord> submit(FinishRecord record) async {
    _saving.add(record.id);
    try {
      await add(record);
      return await _send(record, reportImmediately: true) ?? record;
    } finally {
      _saving.remove(record.id);
    }
  }

  /// Sends every waiting finish, oldest first. Returns how many were sent.
  ///
  /// Stops at the first one that still cannot reach the server, so finishes
  /// arrive in the order they were taken.
  Future<int> flush() {
    return _flushing ??= _flush().whenComplete(() => _flushing = null);
  }

  Future<int> _flush() async {
    await ready();
    if (state.waiting.isEmpty) return 0;
    var sent = 0;
    for (final queued in state.waiting) {
      if (_saving.contains(queued.id) || !contains(queued.id)) continue;
      final record = state.waiting.firstWhere((r) => r.id == queued.id);
      final saved = await _send(record);
      if (saved != null) {
        sent++;
      } else if (contains(record.id)) {
        break; // Still no signal. Leave this and later finishes queued.
      }
    }
    return sent;
  }

  Future<FinishRecord?> _send(
    FinishRecord record, {
    bool reportImmediately = false,
  }) async {
    final repo = ref.read(timingRepositoryProvider);
    FinishRecord saved;
    try {
      saved = await repo.recordFinish(record).timeout(offlineSendTimeout);
    } catch (e) {
      if (!refusedByServer(e) || !contains(record.id)) return null;
      final current = state.waiting.firstWhere((r) => r.id == record.id);
      state = FinishQueue(
        waiting: state.waiting.where((r) => r.id != record.id).toList(),
        rejected: [...state.rejected, current],
      );
      await _persist();
      if (reportImmediately) rethrow;
      if (!_rejections.isClosed) _rejections.add(FinishRejection(current, e));
      return null;
    }
    if (!contains(record.id)) {
      // Undone while it was being sent: take it off the server too.
      await repo.deleteFinishRecord(record.id).timeout(offlineSendTimeout);
      return null;
    }
    final current = state.waiting.firstWhere((r) => r.id == record.id);
    if (current.position != record.position) {
      // An undo moved it up a place while it was being sent.
      try {
        await repo.updateFinishRecord(current).timeout(offlineSendTimeout);
      } catch (_) {
        return null; // keep it for the next flush
      }
    }
    await remove(record.id);
    return saved;
  }
}

final finishOutboxProvider = NotifierProvider<FinishOutbox, FinishQueue>(
  FinishOutbox.new,
);
