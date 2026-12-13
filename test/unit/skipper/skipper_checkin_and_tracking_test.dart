import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mpyc_raceday/features/race_mode/application/race_location_settings.dart';
import 'package:mpyc_raceday/features/race_mode/application/race_track_recorder.dart';
import 'package:mpyc_raceday/features/race_mode/data/models/race_track.dart'
    as app;
import 'package:mpyc_raceday/features/skipper/application/skipper_checkin_service.dart';
import 'package:raceday_domain/data.dart';
import 'package:raceday_domain/testing.dart';

class _Tracking implements TrackingRepository {
  final published = <LivePosition>[];
  final batches = <List<TrackPoint>>[];
  final summaries = <RaceTrackSummary>[];
  bool failUploads = false;

  @override
  Future<void> publishLive(String clubId, LivePosition position) async =>
      published.add(position);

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
    if (failUploads) throw StateError('offline');
    batches.add(points);
  }

  @override
  Future<void> saveTrackSummary(String clubId, RaceTrackSummary s) async =>
      summaries.add(s);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Members implements MemberRepository {
  MemberProfileUpdate? last;
  @override
  Future<void> updateMyProfile(String clubId, MemberProfileUpdate u) async =>
      last = u;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Boats implements BoatRepository {
  final saved = <Boat>[];
  Boat? bySail;
  bool denyWrites = false;
  @override
  Future<Boat?> findBySailNumber(String clubId, String sail) async => bySail;
  @override
  Future<Boat?> getBoat(String id) async => bySail;
  @override
  Future<String> saveBoat(Boat b) async {
    if (denyWrites) throw StateError('rls');
    saved.add(b);
    return b.id.isEmpty ? 'boat-new' : b.id;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

app.TrackPoint _pt(int s) => app.TrackPoint(
  lat: 36.6 + s / 1e4,
  lon: -121.9,
  timestamp: DateTime(2026, 12, 12, 13, 0, s),
  speedKnots: 5,
);

void main() {
  group('SkipperCheckinService', () {
    late _Tracking tracking;
    late _Boats boats;
    late FakeCheckinRepository checkins;
    late SkipperCheckinService svc;

    setUp(() {
      tracking = _Tracking();
      boats = _Boats();
      checkins = FakeCheckinRepository();
      svc = SkipperCheckinService(
        clubId: 'club',
        uid: 'u1',
        members: _Members(),
        boats: boats,
        checkins: checkins,
        tracking: tracking,
      );
    });

    test('self check-in records the skipper and a first position', () async {
      final id = await svc.checkIn(
        const SkipperCheckinInput(
          eventId: 'e1',
          sailNumber: '123',
          boatName: 'Wind',
          boatClass: 'J/24',
          lat: 36.6,
          lon: -121.9,
        ),
      );
      final list = await checkins.watchCheckins('e1').first;
      expect(list.single.id, id);
      expect(list.single.skipperUserId, 'u1');
      expect(list.single.method, CheckinMethod.self);
      expect(list.single.boatId, 'boat-new');
      expect(tracking.published.single.status, 'checked_in');
    });

    test('check-in still succeeds when the fleet is read-only', () async {
      boats.denyWrites = true;
      await svc.checkIn(
        const SkipperCheckinInput(
          eventId: 'e1',
          sailNumber: '9',
          boatName: 'B',
          boatClass: '',
        ),
      );
      expect((await checkins.watchCheckins('e1').first).single.boatId, isNull);
      expect(tracking.published, isEmpty);
    });

    test('an unchanged fleet boat is not rewritten', () async {
      boats.bySail = const Boat(
        id: 'b1',
        clubId: 'club',
        sailNumber: '7',
        boatName: 'Same',
        boatClass: 'C',
      );
      await svc.checkIn(
        const SkipperCheckinInput(
          eventId: 'e1',
          sailNumber: '7',
          boatName: 'Same',
          boatClass: 'C',
        ),
      );
      expect(boats.saved, isEmpty);
      expect((await checkins.watchCheckins('e1').first).single.boatId, 'b1');
    });
  });

  group('RaceTrackRecorder', () {
    test('batches points and keeps them when an upload fails', () async {
      final tracking = _Tracking();
      final rec = RaceTrackRecorder(
        clubId: 'club',
        eventId: 'e1',
        boatKey: 'u1',
        tracking: tracking,
        flushEvery: Duration.zero,
      );
      tracking.failUploads = true;
      await rec.record(_pt(1));
      expect(tracking.batches, isEmpty);
      tracking.failUploads = false;
      await rec.record(_pt(2));
      expect(tracking.batches.single.length, 2);
      expect(rec.storedPoints, 2);

      await rec.finish(distanceNm: 1.5);
      expect(tracking.summaries.single.pointCount, 2);
      expect(tracking.summaries.single.distanceNm, 1.5);
    });

    test('publish broadcasts the latest point', () async {
      final tracking = _Tracking();
      final rec = RaceTrackRecorder(
        clubId: 'club',
        eventId: 'e1',
        boatKey: 'u1',
        sailNumber: '42',
        tracking: tracking,
      );
      await rec.publish(_pt(3));
      expect(tracking.published.single.sailNumber, '42');
      expect(tracking.published.single.status, 'racing');
    });

    test('defaults to 20s flush and timer flushes stationary buffered points', () async {
      final tracking = _Tracking();
      final defaultRec = RaceTrackRecorder(
        clubId: 'club',
        eventId: 'e1',
        boatKey: 'u1',
        tracking: tracking,
      );
      expect(defaultRec.flushEvery, const Duration(seconds: 20));
      await defaultRec.dispose();

      final timerRec = RaceTrackRecorder(
        clubId: 'club',
        eventId: 'e1',
        boatKey: 'u1',
        tracking: tracking,
        flushEvery: const Duration(milliseconds: 20),
      );
      await timerRec.record(_pt(1));
      expect(tracking.batches, isEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(tracking.batches.single.length, 1);
      expect(timerRec.storedPoints, 1);
      await timerRec.dispose();
    });
  });

  group('buildRaceLocationSettings', () {
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    test('configures Android foreground service for active race', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final settings = buildRaceLocationSettings(
        notificationText: 'Wednesday Night · Recording boat position',
      );
      expect(settings, isA<AndroidSettings>());
      final android = settings as AndroidSettings;
      expect(android.accuracy, LocationAccuracy.bestForNavigation);
      expect(android.distanceFilter, 5);
      expect(android.intervalDuration, const Duration(seconds: 5));
      expect(android.foregroundNotificationConfig?.setOngoing, isTrue);
      expect(android.foregroundNotificationConfig?.enableWakeLock, isTrue);
      expect(
        android.foregroundNotificationConfig?.notificationText,
        'Wednesday Night · Recording boat position',
      );
    });

    test('configures iOS background updates for active race', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      final settings = buildRaceLocationSettings();
      expect(settings, isA<AppleSettings>());
      final apple = settings as AppleSettings;
      expect(apple.accuracy, LocationAccuracy.bestForNavigation);
      expect(apple.distanceFilter, 5);
      expect(apple.activityType, ActivityType.otherNavigation);
      expect(apple.pauseLocationUpdatesAutomatically, isFalse);
      expect(apple.allowBackgroundLocationUpdates, isTrue);
      expect(apple.showBackgroundLocationIndicator, isTrue);
    });
  });
}
