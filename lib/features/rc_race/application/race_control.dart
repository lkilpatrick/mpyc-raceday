import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock.dart';
import '../../courses/data/models/fleet_broadcast.dart';
import '../../courses/domain/courses_repository.dart';
import '../../courses/presentation/courses_providers.dart';
import '../../demo/demo_gps_service.dart';
import '../../demo/demo_mode_service.dart';
import '../../timing/domain/timing_repository.dart';
import '../../timing/presentation/timing_providers.dart';
import '../data/models/race_session.dart';
import '../data/rc_race_repository.dart';
import '../presentation/rc_race_providers.dart';

/// The simulated demo fleet. Override in tests.
abstract interface class DemoFleet {
  void start(String eventId);
  void stop();

  /// After a reset: clean demo course and fresh sample check-ins.
  Future<void> reseed(String eventId);
}

class _SharedDemoFleet implements DemoFleet {
  const _SharedDemoFleet();
  @override
  void start(String eventId) => DemoGpsService.shared.startStreaming(eventId);
  @override
  void stop() => DemoGpsService.shared.stopStreaming();
  @override
  Future<void> reseed(String eventId) =>
      DemoModeService.reseedDemoRace(eventId);
}

final demoFleetProvider = Provider<DemoFleet>((ref) => const _SharedDemoFleet());

/// The race session's status, or null while it loads (or offline).
final raceSessionStatusProvider =
    Provider.autoDispose.family<RaceSessionStatus?, String>(
      (ref, eventId) => ref.watch(sessionByIdProvider(eventId)).value?.status,
    );

/// Statuses a race can still be started (or restarted) from.
const startableStatuses = {
  RaceSessionStatus.setup,
  RaceSessionStatus.checkinOpen,
  RaceSessionStatus.startPending,
  RaceSessionStatus.running,
};

/// Thrown when the RC tries to abandon a race whose results are final.
class RaceFinalizedException implements Exception {
  @override
  String toString() => 'Results are final: undo finalize before abandoning';
}

/// The broadcast type for an abandonment [reason].
BroadcastType abandonBroadcastType(String reason) => switch (reason) {
  'Too much wind' => BroadcastType.abandonTooMuchWind,
  'Too little wind' => BroadcastType.abandonTooLittleWind,
  _ => BroadcastType.abandonment,
};

String abandonMessage(String reason) =>
    'RACE ABANDONED — N Flag displayed.'
    '${reason.isEmpty ? '' : ' Reason: $reason.'}'
    ' All boats return to harbor.';

const postponeMessage =
    'RACE POSTPONED — AP Flag displayed. Stand by for further instructions.';

const generalRecallMessage =
    'GENERAL RECALL — First Substitute displayed. '
    'All boats return to the pre-start area; a new start sequence follows.';

/// Everything that has to happen together when the RC starts, recalls,
/// postpones or abandons a race, whichever screen it was done from: the
/// race session every mode watches, the race start record, the demo fleet
/// and the fleet broadcast (which also goes out as a push, except for demo
/// races).
class RaceControl {
  RaceControl({
    required this.sessions,
    required this.timing,
    required this.broadcasts,
    required this.demo,
    required this.clock,
  });

  final RcRaceRepository sessions;
  final TimingRepository timing;
  final CoursesRepository broadcasts;
  final DemoFleet demo;
  final Clock clock;

  Future<RaceSession?> _session(String eventId) =>
      sessions.watchSession(eventId).first;

  /// The gun: the race is running from [startTime] with [raceStartId], so
  /// skippers, crew and spectators see the race clock. Does nothing to a
  /// race that was abandoned, scored or finalized meanwhile.
  Future<void> started(
    String eventId, {
    required String raceStartId,
    required DateTime startTime,
    required String method,
  }) async {
    final session = await _session(eventId);
    if (session == null || !startableStatuses.contains(session.status)) {
      return;
    }
    await sessions.markStarted(
      eventId,
      raceStartId: raceStartId,
      startTime: startTime,
      method: method,
    );
    if (session.isDemo) demo.start(eventId);
  }

  /// General recall: the start is void and a new sequence follows. If the
  /// gun had already gone, the race is back to start pending.
  Future<void> generalRecall(String eventId, {required bool afterStart}) async {
    if (afterStart) await undoStart(eventId);
    await _broadcast(eventId, BroadcastType.generalRecall, generalRecallMessage);
  }

  /// Postponement (AP): the start is void; if the gun had already gone the
  /// race is back to start pending.
  Future<void> postponed(String eventId, {required bool afterStart}) async {
    if (afterStart) await undoStart(eventId);
    await _broadcast(eventId, BroadcastType.postponement, postponeMessage);
  }

  /// Takes back the gun: demo fleet stopped, race back to start pending
  /// with no start time (only from start pending or running).
  Future<void> undoStart(String eventId) async {
    demo.stop();
    await sessions.clearStart(eventId);
  }

  /// Abandonment (N): the race is cancelled for everyone. The demo fleet
  /// stops, the race start is marked abandoned so no finish is recorded or
  /// scored, the session goes to abandoned (other modes stop their clocks
  /// and tracking) and the fleet is told. Abandoning twice does nothing
  /// the second time.
  Future<void> abandon(
    String eventId, {
    String reason = '',
    String? raceStartId,
  }) async {
    demo.stop();
    final session = await _session(eventId);
    if (session == null) return;
    if (session.status == RaceSessionStatus.abandoned) return;
    if (session.status == RaceSessionStatus.finalized) {
      throw RaceFinalizedException();
    }
    await sessions.abandonRace(eventId, reason);
    final ids = {?raceStartId, ?session.raceStartId}..remove('');
    for (final id in ids) {
      await _flagStart(id, abandoned: true);
    }
    await _broadcast(eventId, abandonBroadcastType(reason), abandonMessage(reason));
  }

  /// The status an abandoned race goes back to: start pending if the gun
  /// never went, otherwise scoring (finishes are kept).
  static RaceSessionStatus resumeStatusFor(RaceSession session) =>
      session.startTime == null
      ? RaceSessionStatus.startPending
      : RaceSessionStatus.scoring;

  /// Undoes an abandon, back to [restoreTo] (see [resumeStatusFor]); the
  /// race start takes finishes again.
  Future<void> undoAbandon(
    RaceSession session, {
    RaceSessionStatus? restoreTo,
  }) async {
    if (session.status != RaceSessionStatus.abandoned) return;
    await sessions.unAbandonRace(
      session.id,
      restoreTo: restoreTo ?? resumeStatusFor(session),
    );
    final id = session.raceStartId;
    if (id != null && id.isNotEmpty) await _flagStart(id, abandoned: false);
  }

  /// Back to setup; the demo fleet stops.
  Future<void> reset(String eventId) async {
    demo.stop();
    await sessions.resetRace(eventId);
  }

  /// Cancel and reset (mainly for testing): a race still in progress is
  /// abandoned first, so every phone stops its sequence, finishing and
  /// tracking and the fleet is told; then the run is wiped and the race is
  /// back at setup. A demo race gets fresh sample check-ins.
  Future<void> cancelAndReset(
    RaceSession session, {
    bool clearCheckins = false,
  }) async {
    demo.stop();
    if (!{
      RaceSessionStatus.setup,
      RaceSessionStatus.abandoned,
      RaceSessionStatus.finalized,
    }.contains(session.status)) {
      await abandon(session.id, reason: cancelReason);
    }
    await sessions.resetRace(
      session.id,
      clearCheckins: clearCheckins || session.isDemo,
    );
    if (session.isDemo) await demo.reseed(session.id);
  }

  static const cancelReason = 'Cancelled and reset by RC';

  Future<void> _flagStart(String id, {required bool abandoned}) async {
    final start = await timing.watchRaceStartById(id).first;
    if (start == null || start.isAbandoned == abandoned) return;
    await timing.updateRaceStart(start.copyWith(isAbandoned: abandoned));
  }

  Future<void> _broadcast(String eventId, BroadcastType type, String message) =>
      broadcasts.sendBroadcast(
        FleetBroadcast(
          id: '',
          eventId: eventId,
          sentBy: 'RC',
          message: message,
          type: type,
          sentAt: clock(),
          deliveryCount: 0,
          target: BroadcastTarget.everyone,
        ),
      );
}

final raceControlProvider = Provider<RaceControl>(
  (ref) => RaceControl(
    sessions: ref.watch(rcRaceRepositoryProvider),
    timing: ref.watch(timingRepositoryProvider),
    broadcasts: ref.watch(coursesRepositoryProvider),
    demo: ref.watch(demoFleetProvider),
    clock: ref.watch(clockProvider),
  ),
);
