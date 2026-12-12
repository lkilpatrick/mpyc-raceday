import 'package:cloud_firestore/cloud_firestore.dart';

import 'models/race_session.dart';

/// RC race session operations. Implemented on Firestore (below) and on the
/// backend-neutral domain repositories (`DomainRcRaceRepository`, Supabase).
abstract class RcRaceRepository {
  Stream<RaceSession?> watchTodaysSession();
  Stream<RaceSession?> watchSession(String eventId);
  Future<void> updateStatus(String eventId, RaceSessionStatus status);
  Future<void> setCourse(
    String eventId, {
    required String courseId,
    required String courseName,
    required String courseNumber,
  });

  /// Per-fleet courses, keyed by fleet name, each with courseId, courseName
  /// and courseNumber. The first one also becomes the session's course.
  Future<void> setFleetCourses(
    String eventId,
    Map<String, Map<String, String>> fleetCourses,
  );
  Future<void> setVhfChannel(String eventId, String channel);
  Future<void> recordStart(
    String eventId, {
    required String raceStartId,
    required DateTime startTime,
    required String method,
  });
  /// Start sequence reached the gun: running, with the start time, so all
  /// modes see the live race clock. (race_starts stays the source of truth.)
  Future<void> markStarted(
    String eventId, {
    required DateTime startTime,
    String method = 'start_sequence',
  });

  /// Individual recall (RRS 29.1) notifications to the listed boats.
  Future<void> sendIndividualRecall(
    String eventId,
    List<({String sailNumber, String boatName, String boatId})> boats,
  );
  Future<void> moveToScoring(String eventId);
  Future<void> moveToReview(String eventId);
  Future<void> abandonRace(String eventId, String reason);
  Future<void> unAbandonRace(
    String eventId, {
    RaceSessionStatus restoreTo = RaceSessionStatus.scoring,
  });
  Future<void> resetRace(String eventId);
  Future<void> finalizeResults(String eventId, {String? notes});
  Future<List<RaceSession>> getFinalizedSessions();
}

String individualRecallMessage(String sailNumber) =>
    'INDIVIDUAL RECALL: $sailNumber — You were over the line at the start. '
    'Return and restart.';

/// Firestore implementation on the `race_events` collection.
class FirestoreRcRaceRepository implements RcRaceRepository {
  FirestoreRcRaceRepository({FirebaseFirestore? firestore})
    : _fs = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _fs;

  CollectionReference<Map<String, dynamic>> get _events =>
      _fs.collection('race_events');

  /// Watch today's race event as a RaceSession.
  @override
  Stream<RaceSession?> watchTodaysSession() {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final todayEnd = DateTime(now.year, now.month, now.day + 1);

    return _events
        .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(todayStart))
        .where('date', isLessThan: Timestamp.fromDate(todayEnd))
        .limit(1)
        .snapshots()
        .map((snap) {
          if (snap.docs.isEmpty) return null;
          final doc = snap.docs.first;
          return RaceSession.fromDoc(doc.id, doc.data());
        });
  }

  /// Watch a specific session by ID.
  @override
  Stream<RaceSession?> watchSession(String eventId) {
    return _events.doc(eventId).snapshots().map((snap) {
      if (!snap.exists || snap.data() == null) return null;
      return RaceSession.fromDoc(snap.id, snap.data()!);
    });
  }

  /// Transition the session status.
  @override
  Future<void> updateStatus(String eventId, RaceSessionStatus status) async {
    await _events.doc(eventId).update({'status': status.firestoreValue});
  }

  /// Set the course on the session.
  @override
  Future<void> setCourse(
    String eventId, {
    required String courseId,
    required String courseName,
    required String courseNumber,
  }) async {
    await _events.doc(eventId).update({
      'courseId': courseId,
      'courseName': courseName,
      'courseNumber': courseNumber,
    });
  }

  @override
  Future<void> setFleetCourses(
    String eventId,
    Map<String, Map<String, String>> fleetCourses,
  ) async {
    final first = fleetCourses.values.firstOrNull;
    await _events.doc(eventId).update({
      'fleetCourses': fleetCourses,
      if (first != null) 'courseId': first['courseId'],
      if (first != null) 'courseName': first['courseName'],
      if (first != null) 'courseNumber': first['courseNumber'],
    });
  }

  @override
  Future<void> setVhfChannel(String eventId, String channel) async {
    await _events.doc(eventId).update({'vhfChannel': channel});
  }

  @override
  Future<void> markStarted(
    String eventId, {
    required DateTime startTime,
    String method = 'start_sequence',
  }) async {
    await _events.doc(eventId).update({
      'status': RaceSessionStatus.running.firestoreValue,
      'startTime': Timestamp.fromDate(startTime),
      'startMethod': method,
    });
  }

  @override
  Future<void> sendIndividualRecall(
    String eventId,
    List<({String sailNumber, String boatName, String boatId})> boats,
  ) async {
    final batch = _fs.batch();
    for (final boat in boats) {
      batch.set(_fs.collection('fleet_notifications').doc(), {
        'eventId': eventId,
        'type': 'individual_recall',
        'sailNumber': boat.sailNumber,
        'boatName': boat.boatName,
        'memberId': boat.boatId,
        'message': individualRecallMessage(boat.sailNumber),
        'createdAt': FieldValue.serverTimestamp(),
        'read': false,
      });
    }
    await batch.commit();
  }

  /// Record the race start.
  @override
  Future<void> recordStart(
    String eventId, {
    required String raceStartId,
    required DateTime startTime,
    required String method,
  }) async {
    await _events.doc(eventId).update({
      'status': RaceSessionStatus.running.firestoreValue,
      'raceStartId': raceStartId,
      'startTime': Timestamp.fromDate(startTime),
      'startMethod': method,
    });
  }

  /// Transition to scoring.
  @override
  Future<void> moveToScoring(String eventId) async {
    await _events.doc(eventId).update({
      'status': RaceSessionStatus.scoring.firestoreValue,
    });
  }

  /// Transition to review.
  @override
  Future<void> moveToReview(String eventId) async {
    await _events.doc(eventId).update({
      'status': RaceSessionStatus.review.firestoreValue,
    });
  }

  /// Abandon the race.
  @override
  Future<void> abandonRace(String eventId, String reason) async {
    await _events.doc(eventId).update({
      'status': RaceSessionStatus.abandoned.firestoreValue,
      'abandonedAt': FieldValue.serverTimestamp(),
      'abandonedReason': reason,
    });
  }

  /// Undo an abandon — restore to the given status (default: scoring).
  @override
  Future<void> unAbandonRace(
    String eventId, {
    RaceSessionStatus restoreTo = RaceSessionStatus.scoring,
  }) async {
    await _events.doc(eventId).update({
      'status': restoreTo.firestoreValue,
      'abandonedAt': FieldValue.delete(),
      'abandonedReason': FieldValue.delete(),
    });
  }

  /// Reset a race back to setup — clears all race-run data so the event
  /// can be re-run (e.g. after an improper abandon or rescheduling).
  @override
  Future<void> resetRace(String eventId) async {
    await _events.doc(eventId).update({
      'status': RaceSessionStatus.setup.firestoreValue,
      'startTime': FieldValue.delete(),
      'raceStartId': FieldValue.delete(),
      'startMethod': FieldValue.delete(),
      'abandonedAt': FieldValue.delete(),
      'abandonedReason': FieldValue.delete(),
      'finalizedAt': FieldValue.delete(),
      'clubspotReady': false,
    });
  }

  /// Finalize results and mark clubspot-ready.
  @override
  Future<void> finalizeResults(String eventId, {String? notes}) async {
    await _events.doc(eventId).update({
      'status': RaceSessionStatus.finalized.firestoreValue,
      'finalizedAt': FieldValue.serverTimestamp(),
      'clubspotReady': true,
      // ignore: use_null_aware_elements
      if (notes != null) 'notes': notes,
    });
  }

  /// Get all finalized sessions (for history view).
  /// Avoids composite index by sorting client-side.
  @override
  Future<List<RaceSession>> getFinalizedSessions() async {
    final snap = await _events
        .where('status', whereIn: ['finalized', 'abandoned'])
        .get();
    final sessions = snap.docs
        .map((d) => RaceSession.fromDoc(d.id, d.data()))
        .toList();
    sessions.sort((a, b) {
      return b.date.compareTo(a.date);
    });
    return sessions.take(50).toList();
  }
}
