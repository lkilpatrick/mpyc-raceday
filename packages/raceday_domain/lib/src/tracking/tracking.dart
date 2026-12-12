import 'package:meta/meta.dart';

@immutable
class TrackPoint {
  const TrackPoint({
    required this.lat,
    required this.lon,
    required this.recordedAt,
    this.speedKts,
    this.heading,
    this.accuracyM,
  });

  final double lat;
  final double lon;
  final DateTime recordedAt;
  final double? speedKts;
  final double? heading;
  final double? accuracyM;
}

/// Latest known position of a boat in a race.
@immutable
class LivePosition {
  const LivePosition({
    required this.eventId,
    required this.boatKey,
    required this.lat,
    required this.lon,
    this.boatId,
    this.userId,
    this.sailNumber = '',
    this.boatName = '',
    this.speedKts,
    this.heading,
    this.accuracyM,
    this.source = 'phone',
    this.status = 'racing',
    this.pointCount = 0,
    this.finishedAt,
    this.updatedAt,
  });

  final String eventId;

  /// Boat id, or sail number for boats not in the fleet list.
  final String boatKey;
  final double lat;
  final double lon;
  final String? boatId;
  final String? userId;
  final String sailNumber;
  final String boatName;
  final double? speedKts;
  final double? heading;
  final double? accuracyM;
  final String source;
  final String status;
  final int pointCount;
  final DateTime? finishedAt;
  final DateTime? updatedAt;
}

@immutable
class RaceTrackSummary {
  const RaceTrackSummary({
    required this.id,
    required this.eventId,
    required this.boatKey,
    this.userId,
    this.courseId,
    this.boatName,
    this.sailNumber,
    this.boatClass,
    this.startedAt,
    this.finishedAt,
    this.distanceNm,
    this.maxSpeedKts,
    this.avgSpeedKts,
    this.pointCount = 0,
  });

  final String id;
  final String eventId;
  final String boatKey;
  final String? userId;
  final String? courseId;
  final String? boatName;
  final String? sailNumber;
  final String? boatClass;
  final DateTime? startedAt;
  final DateTime? finishedAt;
  final double? distanceNm;
  final double? maxSpeedKts;
  final double? avgSpeedKts;
  final int pointCount;
}

/// GPS tracking. Live per-tick positions go over a realtime channel
/// ([livePositionStream] / [publishLive]); the database keeps batched
/// points for replay and a latest-position row per boat.
abstract interface class TrackingRepository {
  /// Latest stored positions (for late joiners), then live updates.
  /// Race committee only while the race runs; the server returns nothing
  /// live to anyone else.
  Stream<List<LivePosition>> watchFleetPositions(String clubId, String eventId);

  /// Race viewer feed: each boat's latest position at least the club's
  /// viewer delay old (5 minutes by default), refreshed every [every]. The
  /// server applies the delay; racers get an empty list during their race.
  Stream<List<LivePosition>> watchDelayedPositions(
    String eventId, {
    Duration every = const Duration(seconds: 10),
  });

  /// Low-latency broadcast of this phone's position (not stored).
  Future<void> publishLive(String clubId, LivePosition position);

  /// Stores a batch of points and upserts the boat's latest position.
  Future<void> uploadBatch(
    String clubId,
    String eventId,
    String boatKey,
    List<TrackPoint> points, {
    String? boatId,
    String sailNumber = '',
    String boatName = '',
  });

  Future<List<TrackPoint>> getTrack(
    String eventId,
    String boatKey, {
    DateTime? until,
  });
  Future<List<RaceTrackSummary>> getTracks(String eventId);
  Future<void> saveTrackSummary(String clubId, RaceTrackSummary summary);
}
