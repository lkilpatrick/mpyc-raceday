import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/offline/offline_store.dart';
import 'package:mpyc_raceday/features/race_mode/application/pending_tracks.dart';
import 'package:mpyc_raceday/features/race_mode/application/race_track_recorder.dart';
import 'package:mpyc_raceday/features/race_mode/data/models/race_track.dart'
    as app;
import 'package:raceday_domain/data.dart';

class _Tracking implements TrackingRepository {
  final batches = <List<TrackPoint>>[];
  final summaries = <RaceTrackSummary>[];
  bool offline = false;

  int get uploadedPoints => batches.fold(0, (n, b) => n + b.length);

  @override
  Future<void> uploadBatch(
    String clubId,
    String eventId,
    String boatKey,
    List<TrackPoint> points, {
    String? boatId,
    String sailNumber = '',
    String boatName = '',
  }) async {
    if (offline) throw StateError('no signal');
    batches.add(points);
  }

  @override
  Future<void> saveTrackSummary(String clubId, RaceTrackSummary s) async {
    if (offline) throw StateError('no signal');
    summaries.add(s);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

app.TrackPoint _pt(int s) => app.TrackPoint(
  lat: 36.6 + s / 1e4,
  lon: -121.9,
  timestamp: DateTime.utc(2026, 12, 12, 13, 0, s),
  speedKnots: 5,
);

void main() {
  late _Tracking tracking;
  late PendingTrackStore store;

  RaceTrackRecorder recorder() => RaceTrackRecorder(
    clubId: 'club',
    eventId: 'e1',
    boatKey: 'u1',
    sailNumber: '42',
    tracking: tracking,
    flushEvery: Duration.zero,
    pending: store,
    persistEvery: Duration.zero,
  );

  setUp(() {
    tracking = _Tracking();
    store = PendingTrackStore(MemoryOfflineStore());
    PendingTrackStore.active.clear();
  });

  test('points recorded offline survive the app closing', () async {
    tracking.offline = true;
    final rec = recorder();
    for (var i = 0; i < 5; i++) {
      await rec.record(_pt(i));
    }
    await rec.dispose(); // the app is closed at sea

    final left = await store.all();
    expect(left.single.points, hasLength(5));
    expect(left.single.points.first.recordedAt, DateTime.utc(2026, 12, 12, 13));

    tracking.offline = false;
    expect(await resendPendingTracks(tracking, store), 5);
    expect(tracking.uploadedPoints, 5);
    expect(await store.all(), isEmpty);
  });

  test('finishing without signal keeps the summary for later', () async {
    final rec = recorder();
    await rec.record(_pt(1));
    await rec.record(_pt(2));
    expect(tracking.uploadedPoints, 2);

    tracking.offline = true;
    await rec.record(_pt(3));
    expect(await rec.finish(distanceNm: 3.2, maxSpeedKts: 7), isFalse);
    expect(tracking.summaries, isEmpty);

    tracking.offline = false;
    await resendPendingTracks(tracking, store);
    expect(tracking.uploadedPoints, 3);
    expect(tracking.summaries.single.pointCount, 3);
    expect(tracking.summaries.single.distanceNm, 3.2);
    expect(await store.all(), isEmpty);
  });

  test('a finish with signal leaves nothing on the phone', () async {
    final rec = recorder();
    await rec.record(_pt(1));
    expect(await rec.finish(distanceNm: 1), isTrue);
    expect(tracking.summaries.single.pointCount, 1);
    expect(await store.all(), isEmpty);
  });

  test('reopening the race picks up points left on the phone', () async {
    tracking.offline = true;
    final first = recorder();
    await first.record(_pt(1));
    await first.record(_pt(2));
    await first.dispose();

    tracking.offline = false;
    final second = recorder();
    await second.record(_pt(3));
    expect(tracking.uploadedPoints, 3);
    expect(second.storedPoints, 3);
    expect(await second.finish(), isTrue);
    expect(tracking.summaries.single.pointCount, 3);
  });

  test('a race still being recorded is left to its recorder', () async {
    tracking.offline = true;
    final rec = recorder();
    await rec.record(_pt(1));
    tracking.offline = false;

    expect(await resendPendingTracks(tracking, store), 0);
    expect(tracking.batches, isEmpty);
    await rec.dispose();
  });

  test('no signal and no store still reports the failure', () async {
    tracking.offline = true;
    final rec = RaceTrackRecorder(
      clubId: 'club',
      eventId: 'e1',
      boatKey: 'u1',
      tracking: tracking,
      flushEvery: Duration.zero,
    );
    await rec.record(_pt(1));
    await expectLater(rec.finish(), throwsStateError);
  });
}
