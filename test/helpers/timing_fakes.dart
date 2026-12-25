import 'dart:async';

import 'package:mpyc_raceday/core/clock.dart';
import 'package:mpyc_raceday/features/timing/application/start_sequence_controller.dart';
import 'package:mpyc_raceday/features/timing/data/models/timing_models.dart';
import 'package:mpyc_raceday/features/timing/domain/signal_controller.dart';
import 'package:mpyc_raceday/features/timing/domain/timing_repository.dart';
import 'package:raceday_domain/raceday_domain.dart';

/// In-memory fakes for the timing feature, shared by unit and widget tests.

class FakeTimingRepository implements TimingRepository {
  final created = <RaceStart>[];
  final updates = <RaceStart>[];
  Completer<void>? holdCreate;

  @override
  Future<RaceStart> createRaceStart(RaceStart start) async {
    await holdCreate?.future;
    final saved = start.copyWith(id: 'rs-${created.length + 1}');
    created.add(saved);
    starts[saved.id] = saved;
    return saved;
  }

  @override
  Future<void> updateRaceStart(RaceStart start) async {
    updates.add(start);
    starts[start.id] = start;
    _startStream.add(start);
  }

  /// Race starts by id, for [watchRaceStartById].
  final starts = <String, RaceStart>{};
  final _startStream = StreamController<RaceStart>.broadcast();

  @override
  Stream<RaceStart?> watchRaceStartById(String raceStartId) async* {
    yield starts[raceStartId];
    yield* _startStream.stream.where((s) => s.id == raceStartId);
  }

  // ── Finish records (in memory, streamed like a live query) ──
  final finishes = <FinishRecord>[];
  final _finishStream = StreamController<List<FinishRecord>>.broadcast();
  var _nextFinishId = 1;

  void _emitFinishes() => _finishStream.add(List.of(finishes));

  @override
  Stream<List<FinishRecord>> watchFinishRecords(String raceStartId) async* {
    yield List.of(finishes);
    yield* _finishStream.stream;
  }

  /// While set, every finish save fails like a phone with no signal.
  Object? failFinishSavesWith;
  Completer<void>? holdFinishSave;

  /// How many finish saves reached the fake (failed ones not counted).
  var finishSaves = 0;

  @override
  Future<FinishRecord> recordFinish(FinishRecord record) async {
    if (holdFinishSave != null) await holdFinishSave!.future;
    final fail = failFinishSavesWith;
    if (fail != null) throw fail;
    finishSaves++;
    // Like the real upsert: a record that has an id keeps it, and saving it
    // again replaces the row instead of adding one.
    final saved = record.id.isEmpty
        ? record.copyWith(id: 'f${_nextFinishId++}')
        : record;
    final i = finishes.indexWhere((f) => f.id == saved.id);
    if (i >= 0) {
      finishes[i] = saved;
    } else {
      finishes.add(saved);
    }
    _emitFinishes();
    return saved;
  }

  @override
  Future<void> publishResults(
    String raceStartId,
    List<FinishRecord> results,
  ) async {
    for (final record in results) {
      await recordFinish(record);
    }
  }

  @override
  Future<void> updateFinishRecord(FinishRecord record) async {
    final i = finishes.indexWhere((f) => f.id == record.id);
    finishes[i] = record;
    _emitFinishes();
  }

  @override
  Future<void> deleteFinishRecord(String id) async {
    finishes.removeWhere((f) => f.id == id);
    _emitFinishes();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeSignals implements SignalController {
  FakeSignals(this.clock);
  final Clock clock;
  final fired = <String>[];

  Future<DateTime> _fire(String name) async {
    fired.add(name);
    return clock();
  }

  @override
  Future<DateTime> fireWarningSignal() => _fire('warning');
  @override
  Future<DateTime> firePreparatorySignal() => _fire('prep');
  @override
  Future<DateTime> removePreparatorySignal() => _fire('prepDown');
  @override
  Future<DateTime> fireStartSignal() => _fire('start');
  @override
  Future<DateTime> fireRecallSignal() => _fire('generalRecall');
  @override
  Future<DateTime> fireIndividualRecallSignal() => _fire('individualRecall');
  @override
  Future<DateTime> firePostponeSignal() => _fire('postpone');
  @override
  void dispose() {}
}

class RecordingEffects implements StartSequenceEffects {
  final signals = <StartSignal>[];
  final alerts = <int>[];
  final horns = <int>[];
  @override
  void onSignal(StartSignal signal) => signals.add(signal);
  @override
  void onAlert(int secondsToStart) => alerts.add(secondsToStart);
  @override
  void horn({int count = 1}) => horns.add(count);
}
