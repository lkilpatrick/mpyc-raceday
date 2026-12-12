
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
