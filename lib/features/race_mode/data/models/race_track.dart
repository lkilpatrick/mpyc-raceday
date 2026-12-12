DateTime _parseDateTime(dynamic v) {
  if (v is DateTime) return v;
  if (v is String) return DateTime.parse(v);
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
  return DateTime.now();
}

DateTime? _parseNullableDateTime(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is String) return DateTime.tryParse(v);
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
  return null;
}

class TrackPoint {
  const TrackPoint({
    required this.lat,
    required this.lon,
    required this.timestamp,
    this.speedKnots,
    this.heading,
    this.accuracy,
  });

  final double lat;
  final double lon;
  final DateTime timestamp;
  final double? speedKnots;
  final double? heading;
  final double? accuracy;

  Map<String, dynamic> toMap() => {
        'lat': lat,
        'lon': lon,
        'timestamp': timestamp.toIso8601String(),
        if (speedKnots != null) 'speedKnots': speedKnots,
        if (heading != null) 'heading': heading,
        if (accuracy != null) 'accuracy': accuracy,
      };

  factory TrackPoint.fromMap(Map<String, dynamic> m) => TrackPoint(
        lat: (m['lat'] as num).toDouble(),
        lon: (m['lon'] as num).toDouble(),
        timestamp: _parseDateTime(m['timestamp']),
        speedKnots: (m['speedKnots'] as num?)?.toDouble(),
        heading: (m['heading'] as num?)?.toDouble(),
        accuracy: (m['accuracy'] as num?)?.toDouble(),
      );
}

class RaceTrack {
  const RaceTrack({
    required this.id,
    required this.memberId,
    required this.eventId,
    required this.eventName,
    required this.courseId,
    required this.date,
    required this.startTime,
    this.finishTime,
    required this.points,
    this.boatName,
    this.sailNumber,
    this.boatClass,
    this.distanceNm,
    this.avgSpeedKnots,
    this.maxSpeedKnots,
    this.source = 'skipper',
  });

  final String id;
  final String memberId;
  final String eventId;
  final String eventName;
  final String courseId;
  final DateTime date;
  final DateTime startTime;
  final DateTime? finishTime;
  final List<TrackPoint> points;
  final String? boatName;
  final String? sailNumber;
  final String? boatClass;
  final double? distanceNm;
  final double? avgSpeedKnots;
  final double? maxSpeedKnots;
  /// Source of GPS data: 'skipper', 'rc', 'spectator'
  final String source;

  Map<String, dynamic> toMap() => {
        'memberId': memberId,
        'eventId': eventId,
        'eventName': eventName,
        'courseId': courseId,
        'date': date.toIso8601String(),
        'startTime': startTime.toIso8601String(),
        if (finishTime != null) 'finishTime': finishTime!.toIso8601String(),
        'points': points.map((p) => p.toMap()).toList(),
        if (boatName != null) 'boatName': boatName,
        if (sailNumber != null) 'sailNumber': sailNumber,
        if (boatClass != null) 'boatClass': boatClass,
        if (distanceNm != null) 'distanceNm': distanceNm,
        if (avgSpeedKnots != null) 'avgSpeedKnots': avgSpeedKnots,
        if (maxSpeedKnots != null) 'maxSpeedKnots': maxSpeedKnots,
        'source': source,
        'pointCount': points.length,
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      };

  factory RaceTrack.fromDoc(String id, Map<String, dynamic> m) {
    final pointsList = (m['points'] as List<dynamic>?) ?? [];
    return RaceTrack(
      id: id,
      memberId: m['memberId'] as String? ?? '',
      eventId: m['eventId'] as String? ?? '',
      eventName: m['eventName'] as String? ?? '',
      courseId: m['courseId'] as String? ?? '',
      date: _parseDateTime(m['date']),
      startTime: _parseDateTime(m['startTime']),
      finishTime: _parseNullableDateTime(m['finishTime']),
      points: pointsList
          .map((p) => TrackPoint.fromMap(p as Map<String, dynamic>))
          .toList(),
      boatName: m['boatName'] as String?,
      sailNumber: m['sailNumber'] as String?,
      boatClass: m['boatClass'] as String?,
      distanceNm: (m['distanceNm'] as num?)?.toDouble(),
      avgSpeedKnots: (m['avgSpeedKnots'] as num?)?.toDouble(),
      maxSpeedKnots: (m['maxSpeedKnots'] as num?)?.toDouble(),
      source: m['source'] as String? ?? 'skipper',
    );
  }
}
