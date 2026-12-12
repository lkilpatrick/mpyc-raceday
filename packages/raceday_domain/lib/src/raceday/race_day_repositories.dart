import 'race_day.dart';

abstract interface class RaceStartRepository {
  Stream<List<RaceStart>> watchStarts(String eventId);
  Stream<RaceStart?> watchStart(String startId);
  Future<String> saveStart(RaceStart start);
  Future<void> deleteStart(String startId);
}

abstract interface class CheckinRepository {
  Stream<List<BoatCheckin>> watchCheckins(String eventId);

  /// Creates or updates the check-in for (event, sail number). Returns its id.
  Future<String> saveCheckin(BoatCheckin checkin);
  Future<void> updateStatus(
    String checkinId,
    CheckinStatus status, {
    DateTime? finishedAt,
  });
  Future<void> deleteCheckin(String checkinId);
}

abstract interface class FinishRecordRepository {
  Stream<List<FinishRecord>> watchFinishes(
    String eventId, {
    String? raceStartId,
  });

  /// Finishes for one start, in position order.
  Stream<List<FinishRecord>> watchFinishesForStart(String raceStartId);
  Future<String> saveFinish(FinishRecord record);

  /// Writes a whole scored sheet at once (positions/corrected times).
  Future<void> saveAll(List<FinishRecord> records);
  Future<void> deleteFinish(String finishId);
}
