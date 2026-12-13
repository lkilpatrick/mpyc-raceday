import 'race_event.dart';

abstract interface class RaceEventRepository {
  /// Events with [from] <= eventDate <= [to] (inclusive), oldest first.
  Stream<List<RaceEvent>> watchEvents(
    String clubId, {
    DateTime? from,
    DateTime? to,
  });
  Stream<RaceEvent?> watchEvent(String eventId);
  Future<RaceEvent?> getEvent(String eventId);

  /// Today's events (in the club's timezone), for the RC and skipper screens.
  Stream<List<RaceEvent>> watchTodaysEvents(String clubId);

  Future<String> saveEvent(RaceEvent event);
  Future<void> deleteEvent(String eventId);

  /// Partial update of race-day session fields, e.g. status transitions.
  Future<void> updateSession(
    String eventId, {
    RaceSessionStatus? status,
    String? courseId,
    Map<String, FleetCourse>? fleetCourses,
    DateTime? startedAt,
    String? startMethod,
    bool? checkinsClosed,
    String? abandonedReason,
    bool? clubspotReady,
    String? vhfChannel,
  });

  /// RC starts the race: status running, with the start record and method.
  Future<void> recordStart(
    String eventId, {
    required String raceStartId,
    required DateTime startedAt,
    required String method,
  });

  /// The start was undone (general recall or postponement after the gun):
  /// back to start pending, with no start time, method or start record, so
  /// no mode keeps a race clock running. An abandoned race is left alone.
  Future<void> clearStart(String eventId);

  /// Results final and ready for Clubspot.
  Future<void> finalizeSession(String eventId, {String? notes});

  /// Undo an abandon, back to [restoreTo] (scoring by default).
  Future<void> unAbandonSession(
    String eventId, {
    RaceSessionStatus restoreTo = RaceSessionStatus.scoring,
  });

  /// Back to setup, deleting everything the race run recorded: starts,
  /// finishes, broadcasts, recall notices, live positions and tracks.
  /// Check-ins stay unless [clearCheckins]. Race committee only.
  Future<void> resetSession(String eventId, {bool clearCheckins = false});

  // RC duty roster
  Stream<List<CrewSlot>> watchCrewSlots(String eventId);

  /// Every RC duty slot in the club, for the season calendar.
  Stream<List<CrewSlot>> watchClubCrewSlots(String clubId);
  Future<void> saveCrewSlots(
    String clubId,
    String eventId,
    List<CrewSlot> slots,
  );
  Future<void> respondToCrewSlot(
    String slotId,
    ConfirmationStatus status, {
    String? declineReason,
  });

  /// Slots assigned to the signed-in user, across events.
  Stream<List<CrewSlot>> watchMySlots(String clubId);

  // Series
  Stream<List<SeasonSeries>> watchSeries(String clubId);
  Future<String> saveSeries(SeasonSeries series);
  Future<void> deleteSeries(String seriesId);

  // Boat crews
  Stream<List<BoatCrewAssignment>> watchBoatCrew(
    String clubId, {
    String? eventId,
    String? boatId,
  });
  Stream<List<BoatCrewAssignment>> watchMyBoatCrewAssignments(String clubId);
  Future<String> saveBoatCrewAssignment(BoatCrewAssignment assignment);
  Future<void> deleteBoatCrewAssignment(String assignmentId);
  Future<void> respondToBoatCrewAssignment(
    String assignmentId,
    ConfirmationStatus status,
  );

  /// Crew post-race sign-off: the signed-in user is safely ashore.
  Future<void> signOffCrew(String clubId, {String? eventId, String? boatId});
}
