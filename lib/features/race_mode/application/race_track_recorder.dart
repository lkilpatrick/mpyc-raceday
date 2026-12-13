import 'dart:async';

import 'package:raceday_domain/data.dart' as d;

import '../data/models/race_track.dart';

/// Sends a racing phone's GPS to the backend.
///
/// * [publish] broadcasts the latest position to the race committee's
///   private channel (not stored), throttled by the caller.
/// * [record] buffers points and stores them in batches every
///   [flushEvery]; the batch upload also updates the boat's stored latest
///   position, which the 5-minute-delayed viewer map reads.
/// * [finish] flushes what is left and saves the track summary.
class RaceTrackRecorder {
  RaceTrackRecorder({
    required this.clubId,
    required this.eventId,
    required this.boatKey,
    required this.tracking,
    this.userId,
    this.boatId,
    this.sailNumber = '',
    this.boatName = '',
    this.boatClass,
    this.flushEvery = const Duration(seconds: 20),
  });

  final String clubId;
  final String eventId;
  final String boatKey;
  final d.TrackingRepository tracking;
  final String? userId;
  final String? boatId;
  final String sailNumber;
  final String boatName;
  final String? boatClass;
  final Duration flushEvery;

  final List<d.TrackPoint> _buffer = [];
  DateTime? _lastFlush;
  Timer? _flushTimer;
  int _stored = 0;
  Future<void>? _inFlight;
  bool _disposed = false;

  int get storedPoints => _stored;

  static d.TrackPoint toDomain(TrackPoint p) => d.TrackPoint(
    lat: p.lat,
    lon: p.lon,
    recordedAt: p.timestamp,
    speedKts: p.speedKnots,
    heading: p.heading,
    accuracyM: p.accuracy,
  );

  Future<void> publish(TrackPoint p, {String status = 'racing'}) async {
    try {
      await tracking.publishLive(
        clubId,
        d.LivePosition(
          eventId: eventId,
          boatKey: boatKey,
          lat: p.lat,
          lon: p.lon,
          boatId: boatId,
          userId: userId,
          sailNumber: sailNumber,
          boatName: boatName,
          speedKts: p.speedKnots,
          heading: p.heading,
          accuracyM: p.accuracy,
          source: 'skipper',
          status: status,
          updatedAt: p.timestamp,
        ),
      );
    } catch (_) {
      // Best effort: the stored batches still reach the map.
    }
  }

  Future<void> record(TrackPoint p) async {
    _buffer.add(toDomain(p));
    final now = DateTime.now();
    _lastFlush ??= now;
    if (now.difference(_lastFlush!) >= flushEvery) {
      await flush();
      return;
    }
    if (!_disposed && _flushTimer == null && flushEvery > Duration.zero) {
      _flushTimer = Timer(flushEvery, () {
        _flushTimer = null;
        unawaited(flush());
      });
    }
  }

  Future<void> flush() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (_inFlight != null) return _inFlight;
    if (_buffer.isEmpty) return;
    final batch = List<d.TrackPoint>.of(_buffer);
    _buffer.clear();
    _lastFlush = DateTime.now();
    final f = tracking
        .uploadBatch(
          clubId,
          eventId,
          boatKey,
          batch,
          boatId: boatId,
          sailNumber: sailNumber,
          boatName: boatName,
        )
        .then((_) => _stored += batch.length)
        .catchError((Object _) {
          // Keep the points for the next attempt (weak signal on the water).
          _buffer.insertAll(0, batch);
          return 0;
        });
    _inFlight = f;
    try {
      await f;
    } finally {
      _inFlight = null;
    }
  }

  Future<void> finish({
    DateTime? startedAt,
    DateTime? finishedAt,
    double? distanceNm,
    double? maxSpeedKts,
    double? avgSpeedKts,
    String? courseId,
  }) async {
    _flushTimer?.cancel();
    _flushTimer = null;
    await flush();
    await tracking.saveTrackSummary(
      clubId,
      d.RaceTrackSummary(
        id: '',
        eventId: eventId,
        boatKey: boatKey,
        userId: userId,
        courseId: courseId,
        boatName: boatName,
        sailNumber: sailNumber,
        boatClass: boatClass,
        startedAt: startedAt,
        finishedAt: finishedAt,
        distanceNm: distanceNm,
        maxSpeedKts: maxSpeedKts,
        avgSpeedKts: avgSpeedKts,
        pointCount: _stored,
      ),
    );
  }

  /// Cancels any pending periodic flush timer and flushes buffered points.
  Future<void> dispose() {
    _disposed = true;
    _flushTimer?.cancel();
    _flushTimer = null;
    return flush();
  }
}
