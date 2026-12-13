import 'dart:async';

import '../raceday/race_day.dart';
import '../raceday/race_day_repositories.dart';

/// Minimal in-memory collection with change notifications, for fakes.
class _Table<T> {
  _Table(this.idOf);
  final String Function(T) idOf;
  final Map<String, T> rows = {};
  final _changes = StreamController<void>.broadcast();
  int _seq = 0;

  String newId(String prefix) => '$prefix-${++_seq}';

  void put(T row) {
    rows[idOf(row)] = row;
    _changes.add(null);
  }

  void remove(String id) {
    rows.remove(id);
    _changes.add(null);
  }

  Stream<List<T>> watch(
    bool Function(T) where, [
    int Function(T, T)? sort,
  ]) async* {
    List<T> snapshot() {
      final list = rows.values.where(where).toList();
      if (sort != null) list.sort(sort);
      return list;
    }

    yield snapshot();
    await for (final _ in _changes.stream) {
      yield snapshot();
    }
  }
}

/// In-memory [RaceStartRepository] for tests and controllers.
class FakeRaceStartRepository implements RaceStartRepository {
  final _t = _Table<RaceStart>((r) => r.id);

  @override
  Stream<List<RaceStart>> watchStarts(String eventId) => _t.watch(
    (s) => s.eventId == eventId,
    (a, b) => a.raceNumber.compareTo(b.raceNumber),
  );

  @override
  Stream<RaceStart?> watchStart(String startId) => _t
      .watch((s) => s.id == startId, (a, b) => 0)
      .map((l) => l.isEmpty ? null : l.first);

  @override
  Future<String> saveStart(RaceStart start) async {
    final id = start.id.isEmpty ? _t.newId('start') : start.id;
    _t.put(
      RaceStart(
        id: id,
        clubId: start.clubId,
        eventId: start.eventId,
        raceNumber: start.raceNumber,
        fleetId: start.fleetId,
        className: start.className,
        warningSignalAt: start.warningSignalAt,
        prepSignalAt: start.prepSignalAt,
        startAt: start.startAt,
        isGeneralRecall: start.isGeneralRecall,
        isPostponed: start.isPostponed,
        isAbandoned: start.isAbandoned,
        notes: start.notes,
        isDemo: start.isDemo,
      ),
    );
    return id;
  }

  @override
  Future<void> deleteStart(String startId) async => _t.remove(startId);
}

/// In-memory [CheckinRepository]. One check-in per (event, sail number).
class FakeCheckinRepository implements CheckinRepository {
  final _t = _Table<BoatCheckin>((r) => r.id);

  @override
  Stream<List<BoatCheckin>> watchCheckins(String eventId) => _t.watch(
    (c) => c.eventId == eventId,
    (a, b) => a.sailNumber.compareTo(b.sailNumber),
  );

  @override
  Future<String> saveCheckin(BoatCheckin c) async {
    final existing = _t.rows.values
        .where((r) => r.eventId == c.eventId && r.sailNumber == c.sailNumber)
        .firstOrNull;
    final id = existing?.id ?? (c.id.isEmpty ? _t.newId('checkin') : c.id);
    _t.put(_withId(c, id));
    return id;
  }

  @override
  Future<void> updateStatus(
    String checkinId,
    CheckinStatus status, {
    DateTime? finishedAt,
  }) async {
    final c = _t.rows[checkinId];
    if (c == null) throw StateError('no check-in $checkinId');
    _t.put(
      _withId(c, c.id, status: status, finishedAt: finishedAt ?? c.finishedAt),
    );
  }

  @override
  Future<void> deleteCheckin(String checkinId) async => _t.remove(checkinId);

  static BoatCheckin _withId(
    BoatCheckin c,
    String id, {
    CheckinStatus? status,
    DateTime? finishedAt,
  }) => BoatCheckin(
    id: id,
    clubId: c.clubId,
    eventId: c.eventId,
    sailNumber: c.sailNumber,
    boatId: c.boatId,
    skipperMemberId: c.skipperMemberId,
    skipperUserId: c.skipperUserId,
    boatName: c.boatName,
    skipperName: c.skipperName,
    boatClass: c.boatClass,
    phrfRating: c.phrfRating,
    checkedInAt: c.checkedInAt ?? DateTime.now().toUtc(),
    checkedInBy: c.checkedInBy,
    method: c.method,
    crewCount: c.crewCount,
    crewNames: c.crewNames,
    soulsOnBoard: c.soulsOnBoard,
    safetyEquipmentVerified: c.safetyEquipmentVerified,
    status: status ?? c.status,
    lat: c.lat,
    lon: c.lon,
    finishedAt: finishedAt ?? c.finishedAt,
    notes: c.notes,
    isDemo: c.isDemo,
  );
}

/// In-memory [FinishRecordRepository].
class FakeFinishRecordRepository implements FinishRecordRepository {
  final _t = _Table<FinishRecord>((r) => r.id);

  @override
  Stream<List<FinishRecord>> watchFinishesForStart(String raceStartId) =>
      _t.watch(
        (f) => f.raceStartId == raceStartId,
        (a, b) => (a.position ?? 1 << 30).compareTo(b.position ?? 1 << 30),
      );

  @override
  Stream<List<FinishRecord>> watchFinishes(
    String eventId, {
    String? raceStartId,
  }) => _t.watch(
    (f) =>
        f.eventId == eventId &&
        (raceStartId == null || f.raceStartId == raceStartId),
    (a, b) => (a.position ?? 1 << 30).compareTo(b.position ?? 1 << 30),
  );

  @override
  Future<String> saveFinish(FinishRecord r) async {
    final id = r.id.isEmpty ? _t.newId('finish') : r.id;
    _t.put(
      FinishRecord(
        id: id,
        clubId: r.clubId,
        eventId: r.eventId,
        sailNumber: r.sailNumber,
        raceStartId: r.raceStartId,
        boatCheckinId: r.boatCheckinId,
        boatId: r.boatId,
        boatName: r.boatName,
        finishedAt: r.finishedAt,
        elapsedSeconds: r.elapsedSeconds,
        correctedSeconds: r.correctedSeconds,
        code: r.code,
        position: r.position,
        adjustmentNote: r.adjustmentNote,
        isDemo: r.isDemo,
      ),
    );
    return id;
  }

  @override
  Future<void> saveAll(List<FinishRecord> records) async {
    for (final r in records) {
      await saveFinish(r);
    }
  }

  @override
  Future<void> deleteFinish(String finishId) async => _t.remove(finishId);
}
