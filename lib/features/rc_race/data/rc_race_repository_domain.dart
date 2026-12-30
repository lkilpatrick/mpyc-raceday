import 'package:raceday_domain/data.dart' as d;

import 'models/race_session.dart';
import 'rc_race_repository.dart';

/// RcRaceRepository over the backend-neutral domain repositories (Supabase
/// today). Course names and numbers come from the club's course list,
/// since Postgres stores only course ids on the event.
class DomainRcRaceRepository implements RcRaceRepository {
  DomainRcRaceRepository({
    required this.clubId,
    required this.events,
    required this.courses,
    required this.broadcasts,
  });

  final String clubId;
  final d.RaceEventRepository events;
  final d.CourseRepository courses;
  final d.BroadcastRepository broadcasts;

  Map<String, d.Course>? _courseCache;

  Future<Map<String, d.Course>> _courses() async => _courseCache ??= {
    for (final c in await courses.watchCourses(clubId, activeOnly: false).first)
      c.id: c,
  };

  static RaceSessionStatus statusFrom(d.RaceSessionStatus s) =>
      RaceSessionStatus.fromString(s.wire);

  static d.RaceSessionStatus statusTo(RaceSessionStatus s) =>
      d.RaceSessionStatus.values.firstWhere((v) => v.wire == s.firestoreValue);

  static RaceSession sessionFrom(d.RaceEvent e, Map<String, d.Course> byId) {
    final course = e.courseId == null ? null : byId[e.courseId];
    final start = e.startTime;
    return RaceSession(
      id: e.id,
      name: e.name,
      date: start == null
          ? e.eventDate
          // A club start is a wall-clock time, even on a DST changeover.
          : DateTime(
              e.eventDate.year,
              e.eventDate.month,
              e.eventDate.day,
              start ~/ 60,
              start % 60,
            ),
      status: statusFrom(e.sessionStatus),
      courseId: e.courseId,
      courseName: course?.name,
      courseNumber: course?.courseNumber,
      raceNumber: e.raceNumber,
      fleetClass: e.fleetClass,
      raceStartId: e.raceStartId,
      startTime: e.startedAt,
      startMethod: e.startMethod,
      abandonedAt: e.abandonedAt,
      abandonedReason: e.abandonedReason,
      finalizedAt: e.finalizedAt,
      clubspotReady: e.clubspotReady,
      notes: e.notes,
      isDemo: e.isDemo,
      checkinsClosed: e.checkinsClosed,
      fleetCourses: {
        for (final f in e.fleetCourses.entries)
          f.key: {
            'courseId': f.value.courseId,
            'courseName': byId[f.value.courseId]?.name ?? '',
            'courseNumber': byId[f.value.courseId]?.courseNumber ?? '',
          },
      },
    );
  }

  Future<RaceSession?> _session(d.RaceEvent? e) async =>
      e == null ? null : sessionFrom(e, await _courses());

  @override
  Stream<RaceSession?> watchTodaysSession() => events
      .watchTodaysEvents(clubId)
      .asyncMap((l) => _session(l.isEmpty ? null : l.first));

  @override
  Stream<RaceSession?> watchSession(String eventId) =>
      events.watchEvent(eventId).asyncMap(_session);

  @override
  Future<void> updateStatus(String eventId, RaceSessionStatus status) =>
      events.updateSession(eventId, status: statusTo(status));

  @override
  Future<void> setCourse(
    String eventId, {
    required String courseId,
    required String courseName,
    required String courseNumber,
  }) => events.updateSession(eventId, courseId: courseId);

  @override
  Future<void> setFleetCourses(
    String eventId,
    Map<String, Map<String, String>> fleetCourses,
  ) {
    final mapped = {
      for (final f in fleetCourses.entries)
        if ((f.value['courseId'] ?? '').isNotEmpty)
          f.key: d.FleetCourse(courseId: f.value['courseId']!),
    };
    return events.updateSession(
      eventId,
      fleetCourses: mapped,
      courseId: mapped.values.firstOrNull?.courseId,
    );
  }

  @override
  Future<void> setVhfChannel(String eventId, String channel) =>
      events.updateSession(eventId, vhfChannel: channel);

  @override
  Future<void> recordStart(
    String eventId, {
    required String raceStartId,
    required DateTime startTime,
    required String method,
  }) => events.recordStart(
    eventId,
    raceStartId: raceStartId,
    startedAt: startTime,
    method: method,
  );

  @override
  Future<void> markStarted(
    String eventId, {
    required String raceStartId,
    required DateTime startTime,
    String method = 'manual', // race_events.start_method allows horn | manual
  }) => events.recordStart(
    eventId,
    raceStartId: raceStartId,
    startedAt: startTime,
    method: method,
  );

  @override
  Future<void> clearStart(String eventId) => events.clearStart(eventId);

  @override
  Future<void> sendIndividualRecall(
    String eventId,
    List<({String sailNumber, String boatName, String boatId})> boats,
  ) async {
    for (final b in boats) {
      await broadcasts.addNotification(
        d.FleetNotification(
          id: '',
          clubId: clubId,
          type: 'individual_recall',
          eventId: eventId,
          boatId: b.boatId.isEmpty ? null : b.boatId,
          sailNumber: b.sailNumber,
          boatName: b.boatName,
          message: individualRecallMessage(b.sailNumber),
        ),
      );
    }
  }

  @override
  Future<void> moveToScoring(String eventId) =>
      updateStatus(eventId, RaceSessionStatus.scoring);

  @override
  Future<void> moveToReview(String eventId) =>
      updateStatus(eventId, RaceSessionStatus.review);

  @override
  Future<void> abandonRace(String eventId, String reason) =>
      events.updateSession(
        eventId,
        status: d.RaceSessionStatus.abandoned,
        abandonedReason: reason,
        // An abandoned race has no results to export.
        clubspotReady: false,
      );

  @override
  Future<void> unAbandonRace(
    String eventId, {
    RaceSessionStatus restoreTo = RaceSessionStatus.scoring,
  }) => events.unAbandonSession(eventId, restoreTo: statusTo(restoreTo));

  @override
  Future<void> resetRace(String eventId, {bool clearCheckins = false}) =>
      events.resetSession(eventId, clearCheckins: clearCheckins);

  @override
  Future<void> finalizeResults(String eventId, {String? notes}) =>
      events.finalizeSession(eventId, notes: notes);

  @override
  Future<List<RaceSession>> getFinalizedSessions() async {
    final all = await events.watchEvents(clubId).first;
    final byId = await _courses();
    final done =
        all
            .where(
              (e) =>
                  e.sessionStatus == d.RaceSessionStatus.finalized ||
                  e.sessionStatus == d.RaceSessionStatus.abandoned,
            )
            .map((e) => sessionFrom(e, byId))
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    return done.take(50).toList();
  }
}
