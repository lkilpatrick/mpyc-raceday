import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/offline/offline_store.dart';
import 'package:mpyc_raceday/features/race_mode/application/pending_tracks.dart';
import 'package:mpyc_raceday/features/race_mode/application/race_track_recorder.dart';
import 'package:mpyc_raceday/features/race_mode/data/models/race_track.dart'
    as app;
import 'package:raceday_domain/data.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

class _Tracking implements TrackingRepository {
  final batches = <List<TrackPoint>>[];
  final summaries = <RaceTrackSummary>[];
  bool offline = false;
  Object? failure;
  Completer<void>? delay;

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
    if (delay != null) await delay!.future;
    if (offline) throw StateError('no signal');
    if (failure != null) throw failure!;
    batches.add(points);
  }

  @override
  Future<void> saveTrackSummary(String clubId, RaceTrackSummary s) async {
    if (offline) throw StateError('no signal');
    if (failure != null) throw failure!;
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

  Future<int> resend({String? retryKey, int chunk = 300}) =>
      resendPendingTracks(
        tracking,
        store,
        chunk: chunk,
        retryKey: retryKey,
        canUpload: (track) => track.belongsTo('club', 'u1'),
      );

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
    expect(await resend(), 5);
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
    await resend();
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

  test(
    'a refused summary retries without duplicating accepted points',
    () async {
      final rec = recorder();
      await rec.record(_pt(8));
      tracking.failure = const PostgrestException(
        message: 'refused',
        code: '42501',
      );
      expect(await rec.finish(distanceNm: 4.2), isFalse);
      final pending = (await store.all()).single;
      expect(pending.refused, isTrue);
      expect(pending.points, isEmpty);
      expect(pending.summary!.distanceNm, 4.2);
      tracking.failure = null;
      await resend(retryKey: pending.key);
      expect(tracking.uploadedPoints, 1);
      expect(tracking.summaries.single.pointCount, 1);
      expect(await store.all(), isEmpty);
    },
  );

  test('signing out leaves buffered points for the original skipper', () async {
    var signedIn = true;
    final rec = RaceTrackRecorder(
      clubId: 'club',
      eventId: 'e1',
      boatKey: 'u1',
      userId: 'u1',
      tracking: tracking,
      pending: store,
      isCurrentUser: () => signedIn,
    );
    await rec.record(_pt(1));
    signedIn = false;
    await rec.record(_pt(2));
    await rec.dispose();
    expect(tracking.batches, isEmpty);
    expect((await store.all()).single.points, hasLength(1));
    expect(await resend(), 1);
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

    expect(await resend(), 0);
    expect(tracking.batches, isEmpty);
    await rec.dispose();
  });

  test(
    'a different user or club cannot upload a shared phone’s track',
    () async {
      tracking.offline = true;
      final rec = recorder();
      await rec.record(_pt(5));
      await rec.finish(distanceNm: 1.4);
      tracking.offline = false;
      for (final (club, uid) in [
        ('other', 'u1'),
        ('club', 'u2'),
        ('club', null),
      ]) {
        expect(
          await resendPendingTracks(
            tracking,
            store,
            canUpload: (t) => t.belongsTo(club, uid),
          ),
          0,
        );
        expect(tracking.summaries, isEmpty);
        expect((await store.all()).single.points, hasLength(1));
      }
      expect(await resend(), 1);
      await rec.dispose();
      expect(await store.all(), isEmpty);
      expect(tracking.uploadedPoints, 1);
      expect(tracking.summaries.single.distanceNm, 1.4);
    },
  );

  test(
    'club membership is rechecked between chunks and before a summary',
    () async {
      tracking.offline = true;
      final rec = recorder();
      for (var i = 0; i < 4; i++) {
        await rec.record(_pt(i));
      }
      await rec.finish();
      tracking.offline = false;
      final sent = await resendPendingTracks(
        tracking,
        store,
        chunk: 2,
        canUpload: (track) => tracking.uploadedPoints < 2,
      );
      expect(sent, 2);
      expect(tracking.summaries, isEmpty);
      expect((await store.all()).single.points, hasLength(2));
      expect(await resend(), 2);
      expect(tracking.summaries.single.pointCount, 4);
    },
  );

  test('a refused upload retains every point for manual retry', () async {
    tracking.offline = true;
    final rec = recorder();
    await rec.record(_pt(1));
    await rec.record(_pt(2));
    await rec.finish(distanceNm: 3.8);
    tracking.offline = false;
    tracking.failure = const PostgrestException(
      message: 'permission denied',
      code: '42501',
    );
    expect(await resend(chunk: 1), 0);
    final held = (await store.all()).single;
    expect(held.refused, isTrue);
    expect(held.points, hasLength(2));
    expect(held.summary!.distanceNm, 3.8);
    expect(tracking.summaries, isEmpty);
    tracking.failure = null;
    expect(await resend(), 0);
    expect(await resend(retryKey: held.key), 2);
    expect(tracking.summaries.single.pointCount, 2);
    expect(await store.all(), isEmpty);
  });

  test('reopening mid-resend avoids replaying an in-flight batch', () async {
    tracking.offline = true;
    final first = recorder();
    await first.record(_pt(1));
    await first.record(_pt(2));
    await first.dispose();
    tracking.offline = false;
    tracking.delay = Completer<void>();
    final sending = resend(chunk: 1);
    await pumpEventQueue();
    final second = recorder();
    final live = second.record(_pt(3));
    await pumpEventQueue();
    tracking.delay!.complete();
    expect(await sending, 1);
    await live;
    await second.finish();
    expect(tracking.uploadedPoints, 3);
    expect(tracking.summaries.single.pointCount, 3);
    expect(await store.all(), isEmpty);
  });

  test('finishing during upload drains a later point once', () async {
    final rec = recorder();
    tracking.delay = Completer<void>();
    final first = rec.record(_pt(1));
    await pumpEventQueue();
    final second = rec.record(_pt(2));
    final ending = rec.finish();
    final closing = rec.dispose();
    tracking.delay!.complete();
    await Future.wait([first, second, closing]);
    expect(await ending, isTrue);
    expect(tracking.summaries.single.pointCount, 2);
    expect(tracking.uploadedPoints, 2);
    expect(await store.all(), isEmpty);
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
