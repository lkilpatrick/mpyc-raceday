import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:mpyc_raceday/features/courses/data/models/fleet_broadcast.dart';
import 'package:mpyc_raceday/features/courses/domain/courses_repository.dart';
import 'package:mpyc_raceday/features/courses/presentation/courses_providers.dart';
import 'package:mpyc_raceday/features/rc_race/application/race_control.dart';
import 'package:mpyc_raceday/features/rc_race/data/models/race_session.dart';
import 'package:mpyc_raceday/features/rc_race/data/rc_race_repository.dart';
import 'package:mpyc_raceday/features/rc_race/presentation/rc_race_providers.dart';

/// In-memory race session (one race_events row) that behaves like the
/// Supabase repository and the database guards in
/// 20261213175753_race_abandonment.sql:
/// a start only lands on a startable race, clearing a start only works
/// from start pending or running, and an abandoned race stays abandoned
/// until it is reopened on purpose.
class FakeRcRaceRepository implements RcRaceRepository {
  FakeRcRaceRepository(this.session);

  RaceSession session;
  final calls = <String>[];
  final _changes = StreamController<RaceSession>.broadcast();

  /// Holds the next markStarted until completed (a slow network).
  Completer<void>? holdMarkStarted;

  void _set(RaceSession s) {
    session = s;
    _changes.add(s);
  }

  /// Sets the race as another phone would.
  void setRemotely(RaceSession s) => _set(s);

  @override
  Stream<RaceSession?> watchSession(String eventId) async* {
    yield session;
    yield* _changes.stream;
  }

  @override
  Stream<RaceSession?> watchTodaysSession() => watchSession(session.id);

  @override
  Future<void> markStarted(
    String eventId, {
    required String raceStartId,
    required DateTime startTime,
    String method = 'manual',
  }) async {
    calls.add('markStarted:$raceStartId');
    await holdMarkStarted?.future;
    if (!startableStatuses.contains(session.status)) return;
    _set(
      _copy(
        status: RaceSessionStatus.running,
        raceStartId: raceStartId,
        startTime: startTime,
        startMethod: method,
      ),
    );
  }

  @override
  Future<void> recordStart(
    String eventId, {
    required String raceStartId,
    required DateTime startTime,
    required String method,
  }) => markStarted(
    eventId,
    raceStartId: raceStartId,
    startTime: startTime,
    method: method,
  );

  @override
  Future<void> clearStart(String eventId) async {
    calls.add('clearStart');
    if (session.status != RaceSessionStatus.startPending &&
        session.status != RaceSessionStatus.running) {
      return;
    }
    _set(_copy(status: RaceSessionStatus.startPending, clearStart: true));
  }

  @override
  Future<void> updateStatus(String eventId, RaceSessionStatus status) async {
    calls.add('updateStatus:${status.name}');
    if (session.status == RaceSessionStatus.abandoned) return; // DB guard
    _set(_copy(status: status));
  }

  @override
  Future<void> abandonRace(String eventId, String reason) async {
    calls.add('abandon:$reason');
    _set(
      _copy(
        status: RaceSessionStatus.abandoned,
        abandonedReason: reason,
        abandonedAt: DateTime.utc(2026),
      ),
    );
  }

  @override
  Future<void> unAbandonRace(
    String eventId, {
    RaceSessionStatus restoreTo = RaceSessionStatus.scoring,
  }) async {
    calls.add('unAbandon:${restoreTo.name}');
    _set(_copy(status: restoreTo, clearAbandon: true));
  }

  @override
  Future<void> resetRace(String eventId, {bool clearCheckins = false}) async {
    calls.add(clearCheckins ? 'reset+checkins' : 'reset');
    _set(
      _copy(
        status: RaceSessionStatus.setup,
        clearStart: true,
        clearAbandon: true,
      ),
    );
  }

  @override
  Future<void> moveToScoring(String eventId) =>
      updateStatus(eventId, RaceSessionStatus.scoring);

  @override
  Future<void> moveToReview(String eventId) =>
      updateStatus(eventId, RaceSessionStatus.review);

  @override
  Future<void> finalizeResults(String eventId, {String? notes}) async {
    calls.add('finalize');
    _set(
      _copy(
        status: RaceSessionStatus.finalized,
        notes: notes,
        clubspotReady: true,
        finalizedAt: DateTime.utc(2026, 12, 13, 19, 30),
      ),
    );
  }

  RaceSession _copy({
    RaceSessionStatus? status,
    String? raceStartId,
    DateTime? startTime,
    String? startMethod,
    String? abandonedReason,
    DateTime? abandonedAt,
    String? notes,
    bool? clubspotReady,
    DateTime? finalizedAt,
    bool clearStart = false,
    bool clearAbandon = false,
  }) {
    final s = session;
    return RaceSession(
      id: s.id,
      name: s.name,
      date: s.date,
      status: status ?? s.status,
      courseId: s.courseId,
      courseNumber: s.courseNumber,
      courseName: s.courseName,
      raceStartId: clearStart ? null : (raceStartId ?? s.raceStartId),
      startTime: clearStart ? null : (startTime ?? s.startTime),
      startMethod: clearStart ? null : (startMethod ?? s.startMethod),
      abandonedAt: clearAbandon ? null : (abandonedAt ?? s.abandonedAt),
      abandonedReason: clearAbandon
          ? null
          : (abandonedReason ?? s.abandonedReason),
      notes: notes ?? s.notes,
      clubspotReady: clubspotReady ?? s.clubspotReady,
      finalizedAt: finalizedAt ?? s.finalizedAt,
      isDemo: s.isDemo,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records the fleet broadcasts that would be sent (and pushed).
class FakeBroadcasts implements CoursesRepository {
  final sent = <FleetBroadcast>[];

  @override
  Future<void> sendBroadcast(FleetBroadcast broadcast) async =>
      sent.add(broadcast);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class FakeDemoFleet implements DemoFleet {
  final started = <String>[];
  var stops = 0;
  bool get running => started.isNotEmpty && _runningAfterStop;
  bool _runningAfterStop = false;

  @override
  void start(String eventId) {
    started.add(eventId);
    _runningAfterStop = true;
  }

  @override
  void stop() {
    stops++;
    _runningAfterStop = false;
  }

  final reseeded = <String>[];
  @override
  Future<void> reseed(String eventId) async => reseeded.add(eventId);
}

RaceSession testSession({
  String id = 'evt-1',
  RaceSessionStatus status = RaceSessionStatus.startPending,
  bool isDemo = false,
  String? raceStartId,
  DateTime? startTime,
}) => RaceSession(
  id: id,
  name: 'Test race',
  date: DateTime.utc(2026, 6, 1),
  status: status,
  isDemo: isDemo,
  raceStartId: raceStartId,
  startTime: startTime,
);

/// Overrides that put [sessions], [broadcasts] and [demo] behind the real
/// [RaceControl].
List<Override> raceControlOverrides({
  required FakeRcRaceRepository sessions,
  required FakeBroadcasts broadcasts,
  required FakeDemoFleet demo,
}) => [
  rcRaceRepositoryProvider.overrideWithValue(sessions),
  coursesRepositoryProvider.overrideWithValue(broadcasts),
  demoFleetProvider.overrideWithValue(demo),
  sessionByIdProvider.overrideWith(
    (ref, eventId) => sessions.watchSession(eventId),
  ),
];
