import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/backend_providers.dart';
import 'package:mpyc_raceday/core/offline/offline_store.dart';
import 'package:mpyc_raceday/core/race_day_providers.dart';
import 'package:mpyc_raceday/features/race_mode/application/pending_tracks.dart';
import 'package:mpyc_raceday/features/race_mode/presentation/mobile/track_upload_status.dart';
import 'package:raceday_domain/data.dart';

class _Tracking implements TrackingRepository {
  final summaries = <RaceTrackSummary>[];

  @override
  Future<void> saveTrackSummary(String clubId, RaceTrackSummary summary) async {
    summaries.add(summary);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

PendingTrack _track(String user, String sail, {bool refused = false}) =>
    PendingTrack(
      clubId: 'club',
      eventId: 'practice',
      boatKey: user,
      userId: user,
      sailNumber: sail,
      refused: refused,
      stored: 20,
      summary: RaceTrackSummary(
        id: '',
        eventId: 'practice',
        boatKey: user,
        userId: user,
        finishedAt: DateTime.utc(2026, 12, 19, 19),
        sailNumber: sail,
        pointCount: 20,
      ),
    );

void main() {
  late PendingTrackStore store;
  late _Tracking tracking;

  setUp(() {
    store = PendingTrackStore(MemoryOfflineStore());
    tracking = _Tracking();
  });
  tearDown(() => store.dispose());

  Future<void> show(WidgetTester tester, Widget status) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          pendingTrackStoreProvider.overrideWithValue(store),
          trackingRepositoryProvider.overrideWithValue(tracking),
          currentUidProvider.overrideWithValue('skipper'),
          currentClubIdProvider.overrideWithValue('club'),
        ],
        child: MaterialApp(home: Scaffold(body: status)),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('queued track shows success only after background delivery', (
    tester,
  ) async {
    final pending = _track('skipper', '101');
    await store.put(pending);
    await show(
      tester,
      TrackUploadStatus(trackKey: pending.key, uploaded: false),
    );
    expect(find.textContaining('Waiting to sync'), findsOneWidget);
    expect(find.text('Track uploaded'), findsNothing);
    await resendPendingTracks(
      tracking,
      store,
      canUpload: (t) => t.belongsTo('club', 'skipper'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Track uploaded'), findsOneWidget);
    expect(tracking.summaries.single.pointCount, 20);
  });

  testWidgets(
    'reopened skipper home shows and retries only this account’s refused track',
    (tester) async {
      await store.put(_track('skipper', '101', refused: true));
      await store.put(_track('other', '909', refused: true));
      await show(tester, const PendingTrackNotices());
      expect(find.textContaining('Sail 101'), findsOneWidget);
      expect(find.textContaining('Sail 909'), findsNothing);
      expect(find.textContaining('Upload refused'), findsOneWidget);
      await tester.tap(find.text('Retry upload'));
      await tester.pumpAndSettle();
      expect(find.text('Retry upload'), findsNothing);
      expect(tracking.summaries.single.sailNumber, '101');
      expect((await store.all()).single.sailNumber, '909');
    },
  );
}
