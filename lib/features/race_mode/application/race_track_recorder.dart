import 'dart:async';

import 'package:raceday_domain/data.dart' as d;

import '../../../core/offline/offline_store.dart';
import '../data/models/race_track.dart';
import 'pending_tracks.dart';

/// Sends a racing phone's GPS to the backend.
///
/// * [publish] broadcasts the latest position to the race committee's
///   private channel (not stored), throttled by the caller.
/// * [record] buffers points and stores them in batches every
///   [flushEvery]; the batch upload also updates the boat's stored latest
///   position, which the 5-minute-delayed viewer map reads.
/// * [finish] flushes what is left and saves the track summary.
///
/// With a [pending] store, points not yet uploaded (and a summary saved
/// without signal) are kept on the phone, so closing the app offline loses
/// nothing: they are sent by [resendPendingTracks] or by the next recorder
/// for the same race and boat.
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
    this.pending,
    this.isCurrentUser,
    this.persistEvery = const Duration(seconds: 3),
  }) {
    if (pending != null) {
      _restored = _restore();
    }
  }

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
  final PendingTrackStore? pending;
  final bool Function()? isCurrentUser;
  bool get _authorized => isCurrentUser?.call() ?? true;
  final Duration persistEvery;

  final List<d.TrackPoint> _buffer = [];
  List<d.TrackPoint> _sending = const [];
  Future<void>? _restored;
  Timer? _persistTimer;
  d.RaceTrackSummary? _unsentSummary;
  DateTime? _lastFlush;
  Timer? _flushTimer;
  int _stored = 0;
  Future<void>? _inFlight;
  bool _disposed = false;
  bool _refused = false;
  Future<bool>? _ending;

  int get storedPoints => _stored;

  /// Points recorded but not yet on the server.
  int get unsentPoints => _buffer.length + _sending.length;

  String get key => PendingTrack.keyOf(eventId, boatKey);

  /// Takes over points left on the phone by an earlier recorder for the
  /// same race and boat (the app was closed without signal).
  Future<void> _restore() async {
    try {
      final left = await pending!.resume(key);
      if (left == null || !left.belongsTo(clubId, userId ?? boatKey)) return;
      _unsentSummary = left.summary;
      _buffer.insertAll(0, left.points);
      _stored += left.stored;
    } catch (_) {}
  }

  Future<void> _persist({bool requireSave = false}) async {
    _persistTimer?.cancel();
    _persistTimer = null;
    final store = pending;
    if (store == null) return;
    await _restored;
    try {
      await store.put(
        PendingTrack(
          clubId: clubId,
          eventId: eventId,
          boatKey: boatKey,
          userId: userId,
          boatId: boatId,
          sailNumber: sailNumber,
          boatName: boatName,
          points: [..._sending, ..._buffer],
          stored: _stored,
          summary: _unsentSummary,
          refused: _refused,
        ),
      );
    } catch (_) {
      if (requireSave) rethrow;
    }
  }

  void _schedulePersist() {
    if (pending == null || _persistTimer != null) return;
    _persistTimer = Timer(persistEvery, () => unawaited(_persist()));
  }

  static d.TrackPoint toDomain(TrackPoint p) => d.TrackPoint(
    lat: p.lat,
    lon: p.lon,
    recordedAt: p.timestamp,
    speedKts: p.speedKnots,
    heading: p.heading,
    accuracyM: p.accuracy,
  );

  Future<void> publish(TrackPoint p, {String status = 'racing'}) async {
    if (_disposed || _ending != null || !_authorized) return;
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
    if (_disposed || _ending != null || !_authorized) return;
    _buffer.add(toDomain(p));
    _schedulePersist();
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
    await _restored;
    _flushTimer?.cancel();
    _flushTimer = null;
    if (_inFlight != null) return _inFlight;
    if (_buffer.isEmpty || !_authorized) return;
    final batch = List<d.TrackPoint>.of(_buffer);
    _buffer.clear();
    _sending = batch;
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
        .timeout(offlineSendTimeout)
        .then((_) {
          _refused = false;
          _stored += batch.length;
        })
        .catchError((Object error) {
          _refused = refusedByServer(error);
          // Keep the points for the next attempt (weak signal on the water).
          _buffer.insertAll(0, batch);
        })
        .whenComplete(() {
          _sending = const [];
          return _persist();
        });
    _inFlight = f;
    try {
      await f;
    } finally {
      _inFlight = null;
    }
  }

  /// Uploads what is left and saves the track summary.
  ///
  /// Returns false when there was no signal: the points and the summary are
  /// then kept on the phone (with a [pending] store) and sent later.
  Future<bool> finish({
    DateTime? startedAt,
    DateTime? finishedAt,
    double? distanceNm,
    double? maxSpeedKts,
    double? avgSpeedKts,
    String? courseId,
  }) {
    return _ending ??=
        _finish(
          startedAt: startedAt,
          finishedAt: finishedAt,
          distanceNm: distanceNm,
          maxSpeedKts: maxSpeedKts,
          avgSpeedKts: avgSpeedKts,
          courseId: courseId,
        ).catchError((Object error, StackTrace stack) {
          _ending = null;
          Error.throwWithStackTrace(error, stack);
        });
  }

  Future<bool> _finish({
    DateTime? startedAt,
    DateTime? finishedAt,
    double? distanceNm,
    double? maxSpeedKts,
    double? avgSpeedKts,
    String? courseId,
  }) async {
    _flushTimer?.cancel();
    _flushTimer = null;
    // A point can arrive after an earlier batch left the phone.
    await _inFlight;
    await flush();
    final summary = d.RaceTrackSummary(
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
    );
    if (_buffer.isNotEmpty || !_authorized) {
      // No signal: the summary waits until the last points are up.
      return _keepForLater(summary);
    }
    try {
      await tracking
          .saveTrackSummary(clubId, summary)
          .timeout(offlineSendTimeout);
    } catch (e) {
      _refused = refusedByServer(e);
      if (pending == null && _refused) rethrow;
      return _keepForLater(summary);
    }
    _unsentSummary = null;
    await _persist();
    PendingTrackStore.active.remove(key);
    return true;
  }

  Future<bool> _keepForLater(d.RaceTrackSummary summary) async {
    if (pending == null) {
      throw StateError('No signal: the track could not be uploaded');
    }
    _unsentSummary = summary;
    await _persist(requireSave: true);
    PendingTrackStore.active.remove(key);
    return false;
  }

  /// Cancels any pending periodic flush timer and flushes buffered points.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    // Once finish() has handed this track to background sync, never write
    // our old buffer back over a successful resend when the screen closes.
    final ending = _ending;
    if (ending != null) {
      try {
        await ending;
        return;
      } catch (_) {
        // A failed finish still needs to release its recorder.
      }
    }
    _flushTimer?.cancel();
    _flushTimer = null;
    try {
      await flush();
    } finally {
      await _persist();
      PendingTrackStore.active.remove(key);
    }
  }
}
