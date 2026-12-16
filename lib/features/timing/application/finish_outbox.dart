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

/// Finishes and letter scores taken without signal, kept on the phone and
/// sent when the connection comes back.
///
/// Each record already carries its final id, so sending one twice (a reply
/// lost on the way back) updates the same row instead of adding another.
class FinishOutbox extends Notifier<List<FinishRecord>> {
  static const storeKey = 'raceday.finish_outbox.v1';

  final _rejections = StreamController<FinishRejection>.broadcast();
  Future<void>? _loaded;
  Future<int>? _flushing;

  /// Finishes the server refused when they were sent later.
  Stream<FinishRejection> get rejections => _rejections.stream;

  @override
  List<FinishRecord> build() {
    ref.onDispose(_rejections.close);
    _loaded = _load();
    return const [];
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
    final saved = raw.map(finishFromJson).whereType<FinishRecord>();
    final ids = state.map((r) => r.id).toSet();
    state = [...saved.where((r) => !ids.contains(r.id)), ...state];
  }

  Future<void> _persist() async {
    try {
      await _store.write(storeKey, [for (final r in state) finishToJson(r)]);
    } catch (_) {
      // Still held in memory for this session.
    }
  }

  /// Waits until finishes kept from an earlier session are loaded.
  Future<void> ready() => _loaded ?? Future.value();

  bool contains(String id) => state.any((r) => r.id == id);

  List<FinishRecord> forStart(String raceStartId) =>
      state.where((r) => r.raceStartId == raceStartId).toList();

  Future<void> add(FinishRecord record) async {
    await ready();
    state = [...state.where((r) => r.id != record.id), record];
    await _persist();
  }

  /// Replaces a waiting record (a position moved after an undo).
  Future<void> replace(FinishRecord record) async {
    await ready();
    if (!contains(record.id)) return;
    state = [
      for (final r in state)
        if (r.id == record.id) record else r,
    ];
    await _persist();
  }

  Future<void> remove(String id) async {
    await ready();
    if (!contains(id)) return;
    state = state.where((r) => r.id != id).toList();
    await _persist();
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
    if (state.isEmpty) return 0;
    var sent = 0;
    for (final record in List<FinishRecord>.of(state)) {
      if (!contains(record.id)) continue; // undone before it was sent
      final repo = ref.read(timingRepositoryProvider);
      var refused = false;
      try {
        await repo.recordFinish(record).timeout(offlineSendTimeout);
      } catch (e) {
        if (!refusedByServer(e)) break; // still no signal: try later
        refused = true;
        if (!_rejections.isClosed) {
          _rejections.add(FinishRejection(record, e));
        }
      }
      if (!contains(record.id)) {
        // Undone while it was being sent: take it off the server too.
        if (!refused) {
          try {
            await repo
                .deleteFinishRecord(record.id)
                .timeout(offlineSendTimeout);
          } catch (_) {}
        }
        continue;
      }
      final current = state.firstWhere((r) => r.id == record.id);
      if (!refused && current.position != record.position) {
        // An undo moved it up a place while it was being sent.
        try {
          await repo.updateFinishRecord(current).timeout(offlineSendTimeout);
        } catch (_) {
          continue; // keep it; the next flush sends the new position
        }
      }
      state = state.where((r) => r.id != record.id).toList();
      await _persist();
      if (!refused) sent++;
    }
    return sent;
  }
}

final finishOutboxProvider = NotifierProvider<FinishOutbox, List<FinishRecord>>(
  FinishOutbox.new,
);
