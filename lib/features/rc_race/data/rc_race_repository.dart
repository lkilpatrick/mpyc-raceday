
import 'models/race_session.dart';

/// RC race session operations backed by Supabase domain repositories
/// (`DomainRcRaceRepository`).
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
  /// Start sequence reached the gun: running, with the start time and race
  /// start record, so all modes see the live race clock and the RC scores
  /// the right start. A race that was scored, finalized or abandoned is
  /// left alone.
  Future<void> markStarted(
    String eventId, {
    required String raceStartId,
    required DateTime startTime,
    String method = 'manual', // race_events.start_method allows horn | manual
  });

  /// The start was undone (general recall or postponement after the gun):
  /// back to start pending with no start time, so race clocks stop.
  Future<void> clearStart(String eventId);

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
  /// Back to setup with every start, finish, broadcast and track of the run
  /// deleted. Check-ins stay unless [clearCheckins].
  Future<void> resetRace(String eventId, {bool clearCheckins = false});
  Future<void> finalizeResults(String eventId, {String? notes});
  Future<List<RaceSession>> getFinalizedSessions();
}

String individualRecallMessage(String sailNumber) =>
    'INDIVIDUAL RECALL: $sailNumber — You were over the line at the start. '
    'Return and restart.';
