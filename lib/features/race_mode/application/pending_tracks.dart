import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:raceday_domain/data.dart' as d;

import '../../../core/offline/offline_store.dart';

/// Track points (and a finished race's summary) that could not be uploaded
/// yet, kept on the phone per race and boat.
class PendingTrack {
  const PendingTrack({
    required this.clubId,
    required this.eventId,
    required this.boatKey,
    this.userId,
    this.boatId,
    this.sailNumber = '',
    this.boatName = '',
    this.points = const [],
    this.stored = 0,
    this.summary,
    this.refused = false,
  });

  final String clubId;
  final String eventId;
  final String boatKey;
  final String? userId;
  final String? boatId;
  final String sailNumber;
  final String boatName;
  final List<d.TrackPoint> points;

  /// Points of this race already on the server.
  final int stored;

  /// The race summary, when the race was finished without signal.
  final d.RaceTrackSummary? summary;

  /// Permanent refusals need attention rather than another timed resend.
  final bool refused;

  /// The backend attributes every uploaded point to the current login.
  /// Older recordings used the skipper's uid as the boat key.
  bool belongsTo(String? club, String? uid) =>
      uid != null &&
      uid.isNotEmpty &&
      club == clubId &&
      (userId ?? boatKey) == uid &&
      (summary?.userId == null || summary!.userId == uid);

  String get key => keyOf(eventId, boatKey);
  static String keyOf(String eventId, String boatKey) => '$eventId|$boatKey';

  bool get isEmpty => points.isEmpty && summary == null;

  PendingTrack copyWith({
    List<d.TrackPoint>? points,
    int? stored,
    d.RaceTrackSummary? summary,
    bool clearSummary = false,
    bool? refused,
  }) => PendingTrack(
    clubId: clubId,
    eventId: eventId,
    boatKey: boatKey,
    userId: userId,
    boatId: boatId,
    sailNumber: sailNumber,
    boatName: boatName,
    points: points ?? this.points,
    refused: refused ?? this.refused,
    stored: stored ?? this.stored,
    summary: clearSummary ? null : (summary ?? this.summary),
  );

  Map<String, Object?> toJson() => {
    'clubId': clubId,
    'eventId': eventId,
    'boatKey': boatKey,
    'userId': userId,
    'boatId': boatId,
    'sailNumber': sailNumber,
    'boatName': boatName,
    'stored': stored,
    if (refused) 'refused': true,
    'points': [
      for (final p in points)
        [
          p.lat,
          p.lon,
          p.recordedAt.toUtc().millisecondsSinceEpoch,
          p.speedKts,
          p.heading,
          p.accuracyM,
        ],
    ],
    'summary': summary == null ? null : _summaryToJson(summary!),
  };

  static PendingTrack? fromJson(Object? json) {
    if (json is! Map) return null;
    try {
      double? n(Object? v) => (v as num?)?.toDouble();
      return PendingTrack(
        clubId: json['clubId'] as String,
        eventId: json['eventId'] as String,
        boatKey: json['boatKey'] as String,
        userId: json['userId'] as String?,
        boatId: json['boatId'] as String?,
        sailNumber: (json['sailNumber'] as String?) ?? '',
        boatName: (json['boatName'] as String?) ?? '',
        stored: (json['stored'] as num?)?.toInt() ?? 0,
        refused: json['refused'] == true,
        points: [
          for (final p in (json['points'] as List? ?? const []))
            d.TrackPoint(
              lat: n((p as List)[0])!,
              lon: n(p[1])!,
              recordedAt: DateTime.fromMillisecondsSinceEpoch(
                (p[2] as num).toInt(),
                isUtc: true,
              ),
              speedKts: n(p[3]),
              heading: n(p[4]),
              accuracyM: n(p[5]),
            ),
        ],
        summary: _summaryFromJson(json['summary']),
      );
    } catch (_) {
      return null;
    }
  }
}

Map<String, Object?> _summaryToJson(d.RaceTrackSummary s) => {
  'eventId': s.eventId,
  'boatKey': s.boatKey,
  'userId': s.userId,
  'courseId': s.courseId,
  'boatName': s.boatName,
  'sailNumber': s.sailNumber,
  'boatClass': s.boatClass,
  'startedAt': s.startedAt?.toUtc().toIso8601String(),
  'finishedAt': s.finishedAt?.toUtc().toIso8601String(),
  'distanceNm': s.distanceNm,
  'maxSpeedKts': s.maxSpeedKts,
  'avgSpeedKts': s.avgSpeedKts,
  'pointCount': s.pointCount,
};

d.RaceTrackSummary? _summaryFromJson(Object? json) {
  if (json is! Map) return null;
  DateTime? t(Object? v) => v == null ? null : DateTime.parse(v as String);
  double? n(Object? v) => (v as num?)?.toDouble();
  return d.RaceTrackSummary(
    id: '',
    eventId: json['eventId'] as String,
    boatKey: json['boatKey'] as String,
    userId: json['userId'] as String?,
    courseId: json['courseId'] as String?,
    boatName: json['boatName'] as String?,
    sailNumber: json['sailNumber'] as String?,
    boatClass: json['boatClass'] as String?,
    startedAt: t(json['startedAt']),
    finishedAt: t(json['finishedAt']),
    distanceNm: n(json['distanceNm']),
    maxSpeedKts: n(json['maxSpeedKts']),
    avgSpeedKts: n(json['avgSpeedKts']),
    pointCount: (json['pointCount'] as num?)?.toInt() ?? 0,
  );
}

/// Reads and writes [PendingTrack]s. Writes are queued one after another so
/// two recorders never overwrite each other's changes.
class PendingTrackStore {
  PendingTrackStore(this._store);

  static const storeKey = 'raceday.track_outbox.v1';
  // Recorders sharing this store share its write queue. Independent stores
  // must not wait on a previous session's pending I/O.
  late Future<void> _chain = Future.value();

  final OfflineStore _store;
  final _changes = StreamController<String>.broadcast();
  Stream<String> get changes => _changes.stream;
  void dispose() => _changes.close();

  // Only one uploader can own a race/boat at a time. A recorder opened
  // during a resend waits for the current batch before reading its leftovers.
  static final _resending = <String, Completer<void>>{};

  Future<PendingTrack?> resume(String key) async {
    active.add(key);
    await _resending[key]?.future;
    return get(key);
  }

  /// Races being recorded right now; [resendPendingTracks] leaves them to
  /// their recorder.
  static final active = <String>{};

  Future<T> _locked<T>(Future<T> Function() body) {
    final result = _chain.then((_) => body());
    _chain = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<Map<String, PendingTrack>> _readAll() async {
    final raw = await _store.read(storeKey);
    if (raw is! Map) return {};
    return {
      for (final e in raw.entries)
        e.key as String: ?PendingTrack.fromJson(e.value),
    };
  }

  Future<void> _writeAll(Map<String, PendingTrack> all) => _store.write(
    storeKey,
    all.isEmpty ? null : {for (final e in all.entries) e.key: e.value.toJson()},
  );

  Future<List<PendingTrack>> all() => _locked(() async {
    return (await _readAll()).values.toList();
  });

  Future<PendingTrack?> get(String key) => _locked(() async {
    return (await _readAll())[key];
  });

  /// Saves [track], or removes it when nothing is left to send.
  Future<void> put(PendingTrack track) => _locked(() async {
    final all = await _readAll();
    if (track.isEmpty) {
      if (all.remove(track.key) == null) return;
    } else {
      all[track.key] = track;
    }
    await _writeAll(all);
    if (!_changes.isClosed) _changes.add(track.key);
  });
}

final pendingTrackStoreProvider = Provider<PendingTrackStore>((ref) {
  final store = PendingTrackStore(ref.watch(offlineStoreProvider));
  ref.onDispose(store.dispose);
  return store;
});

final pendingTrackProvider = FutureProvider.autoDispose
    .family<PendingTrack?, String>((ref, key) {
      final store = ref.watch(pendingTrackStoreProvider);
      final sub = store.changes
          .where((k) => k == key)
          .listen((_) => ref.invalidateSelf());
      ref.onDispose(sub.cancel);
      return store.get(key);
    });

/// Upload inactive tracks belonging to the current session. Recheck ownership
/// before every network request because the account can change mid-upload.
Future<int> resendPendingTracks(
  d.TrackingRepository tracking,
  PendingTrackStore store, {
  required bool Function(PendingTrack) canUpload,
  int chunk = 300,
  String? retryKey,
}) async {
  if (chunk <= 0) throw ArgumentError.value(chunk, 'chunk');
  var sent = 0;
  for (final saved in await store.all()) {
    final key = saved.key;
    if ((retryKey != null && key != retryKey) ||
        (saved.refused && retryKey == null) ||
        !canUpload(saved) ||
        PendingTrackStore.active.contains(key) ||
        PendingTrackStore._resending.containsKey(key)) {
      continue;
    }
    final done = PendingTrackStore._resending[key] = Completer<void>();
    try {
      // Another sync may have advanced the queue since all() was read.
      final track = await store.get(key);
      if (track == null || (track.refused && retryKey == null)) continue;
      sent += await _resendTrack(
        tracking,
        store,
        track,
        chunk,
        () => !PendingTrackStore.active.contains(key) && canUpload(track),
      );
    } finally {
      PendingTrackStore._resending.remove(key);
      done.complete();
    }
  }
  return sent;
}

Future<int> _resendTrack(
  d.TrackingRepository tracking,
  PendingTrackStore store,
  PendingTrack track,
  int chunk,
  bool Function() canContinue,
) async {
  var sent = 0;
  while (track.points.isNotEmpty) {
    if (!canContinue()) return sent;
    final batch = track.points.take(chunk).toList();
    try {
      await tracking
          .uploadBatch(
            track.clubId,
            track.eventId,
            track.boatKey,
            batch,
            boatId: track.boatId,
            sailNumber: track.sailNumber,
            boatName: track.boatName,
          )
          .timeout(offlineSendTimeout);
    } catch (e) {
      await _markFailure(store, track, e);
      return sent;
    }
    sent += batch.length;
    track = track.copyWith(
      points: track.points.skip(batch.length).toList(),
      stored: track.stored + batch.length,
      refused: false,
    );
    await store.put(track);
  }
  final summary = track.summary;
  if (summary == null || !canContinue()) return sent;
  try {
    await tracking
        .saveTrackSummary(
          track.clubId,
          d.RaceTrackSummary(
            id: '',
            eventId: summary.eventId,
            boatKey: summary.boatKey,
            userId: summary.userId,
            courseId: summary.courseId,
            boatName: summary.boatName,
            sailNumber: summary.sailNumber,
            boatClass: summary.boatClass,
            startedAt: summary.startedAt,
            finishedAt: summary.finishedAt,
            distanceNm: summary.distanceNm,
            maxSpeedKts: summary.maxSpeedKts,
            avgSpeedKts: summary.avgSpeedKts,
            pointCount: track.stored,
          ),
        )
        .timeout(offlineSendTimeout);
  } catch (e) {
    await _markFailure(store, track, e);
    return sent;
  }
  await store.put(track.copyWith(clearSummary: true));
  return sent;
}

Future<void> _markFailure(
  PendingTrackStore store,
  PendingTrack track,
  Object error,
) async {
  final refused = refusedByServer(error);
  if (track.refused != refused) {
    await store.put(track.copyWith(refused: refused));
  }
}
