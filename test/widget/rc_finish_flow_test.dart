import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/clock.dart';
import 'package:mpyc_raceday/core/offline/offline_store.dart';
import 'package:mpyc_raceday/features/boat_checkin/data/models/boat_checkin.dart';
import 'package:mpyc_raceday/features/boat_checkin/presentation/boat_checkin_providers.dart';
import 'package:mpyc_raceday/features/rc_race/data/models/race_session.dart';
import 'package:mpyc_raceday/features/rc_race/presentation/mobile/steps/rc_review_step.dart';
import 'package:mpyc_raceday/features/rc_race/presentation/mobile/steps/rc_scoring_step.dart';
import 'package:mpyc_raceday/features/rc_race/presentation/rc_race_providers.dart';
import 'package:mpyc_raceday/features/timing/application/finish_outbox.dart';
import 'package:mpyc_raceday/features/timing/data/models/timing_models.dart';
import 'package:mpyc_raceday/features/timing/presentation/timing_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../helpers/race_control_fakes.dart';
import '../helpers/timing_fakes.dart';

final _start = DateTime.utc(2026, 12, 19, 18);
BoatCheckin _boat(String sail) => BoatCheckin(
  id: 'entry-$sail',
  eventId: 'event',
  boatId: 'boat-$sail',
  sailNumber: sail,
  boatName: 'Kite $sail',
  skipperName: 'Sample skipper',
  boatClass: 'One design',
  checkedInAt: _start,
  checkedInBy: 'rc',
  crewCount: 3,
  safetyEquipmentVerified: true,
);

FinishRecord _finish(String sail) => FinishRecord(
  id: 'finish-$sail',
  raceStartId: 'start',
  sailNumber: sail,
  boatName: 'Kite $sail',
  finishTimestamp: _start.add(const Duration(minutes: 20)),
  elapsedSeconds: 1200,
  position: 1,
);

void main() {
  late FakeTimingRepository timing;
  late FakeRcRaceRepository rc;
  late MemoryOfflineStore store;
  late List<BoatCheckin> fleet;
  late DateTime now;

  setUp(() {
    now = _start.add(const Duration(minutes: 20));
    timing = FakeTimingRepository();
    store = MemoryOfflineStore();
    fleet = [_boat('101'), _boat('202')];
  });

  Future<void> open(
    WidgetTester tester, {
    bool scoring = false,
    Stream<List<FinishRecord>> Function()? results,
    Stream<List<BoatCheckin>> Function()? checkins,
  }) async {
    final session = RaceSession(
      id: 'event',
      name: 'Practice race',
      date: _start,
      status: scoring ? RaceSessionStatus.scoring : RaceSessionStatus.review,
      raceStartId: 'start',
      startTime: _start,
    );
    rc = FakeRcRaceRepository(session);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          clockProvider.overrideWithValue(() => now),
          rcRaceRepositoryProvider.overrideWithValue(rc),
          timingRepositoryProvider.overrideWithValue(timing),
          offlineStoreProvider.overrideWithValue(store),
          eventCheckinsProvider('event').overrideWith(
            (_) => checkins?.call() ?? Stream.value(List.of(fleet)),
          ),
          if (results != null)
            finishRecordsProvider('start').overrideWith((_) => results()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: scoring
                ? RcScoringStep(session: session)
                : RcReviewStep(session: session),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> finalize(WidgetTester tester) async {
    final button = find.text('Finalize Results');
    await tester.scrollUntilVisible(
      button,
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('an extra sail cannot stand in for a missing finisher', (
    tester,
  ) async {
    timing.finishes.addAll([_finish('101'), _finish('999')]);
    await open(tester, scoring: true);
    await tester.pump(const Duration(seconds: 3));
    expect(rc.calls, isEmpty);
  });

  testWidgets('undo during the countdown cancels automatic review', (
    tester,
  ) async {
    timing.finishes.addAll([_finish('101'), _finish('202')]);
    await open(tester, scoring: true);
    await timing.deleteFinishRecord('finish-202');
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(rc.calls, isEmpty);
  });

  testWidgets('refresh after offline upload protects a finisher from DNF', (
    tester,
  ) async {
    timing.finishes.add(_finish('101'));
    await store.write(FinishOutbox.storeKey, [finishToJson(_finish('202'))]);
    // Realtime has not delivered the write yet. A new subscription sees it.
    await open(tester, results: () => Stream.value(List.of(timing.finishes)));
    await finalize(tester);
    expect(find.text('FINALIZE'), findsOneWidget);
    await tester.tap(find.text('FINALIZE'));
    await tester.pumpAndSettle();
    expect(rc.calls, ['finalize']);
    expect(timing.finishes.map((f) => f.sailNumber), ['101', '202']);
    expect(
      timing.finishes.every((f) => f.letterScore == LetterScore.finished),
      isTrue,
    );
  });

  testWidgets('an unavailable check-in list never means an empty fleet', (
    tester,
  ) async {
    await open(tester, checkins: () => Stream.error(StateError('no signal')));
    await tester.pump(const Duration(milliseconds: 100));
    final button = find.text('Finalize Results');
    await tester.scrollUntilVisible(
      button,
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
    await tester.tap(button);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(AlertDialog), findsNothing);
    expect(rc.calls, isEmpty);
  });

  testWidgets('a finish arriving during confirmation cancels a stale DNF', (
    tester,
  ) async {
    timing.finishes.add(_finish('101'));
    await open(tester);
    await finalize(tester);
    expect(find.text('DNF & FINALIZE'), findsOneWidget);
    await timing.recordFinish(_finish('202'));
    await tester.pump();
    await tester.tap(find.text('DNF & FINALIZE'));
    await tester.pumpAndSettle();
    expect(timing.finishes, hasLength(2));
    expect(rc.calls, isEmpty);
    expect(find.textContaining('Scores or check-ins changed'), findsOneWidget);
    await finalize(tester);
    expect(find.text('FINALIZE'), findsOneWidget);
  });

  testWidgets('close crossings keep separate times in the order tapped', (
    tester,
  ) async {
    await open(tester, scoring: true);
    final first = now;
    await tester.tap(find.text('FINISH'));
    await tester.pump();
    now = first.add(const Duration(milliseconds: 450));
    await tester.tap(find.text('FINISH'));
    await tester.pump();
    expect(find.textContaining('2 times waiting'), findsOneWidget);
    await tester.tap(find.text('101'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.text('202'));
    await tester.pump();
    await tester.pump();
    expect(timing.finishes.map((f) => f.finishTimestamp), [first, now]);
    expect(timing.finishes.map((f) => f.position), [1, 2]);
    await tester.pump(const Duration(seconds: 3));
    expect(rc.calls, ['updateStatus:review']);
  });

  testWidgets(
    'refusal survives review, blocks locking, and retries the original result',
    (tester) async {
      fleet = [_boat('101')];
      await store.write(FinishOutbox.storeKey, [finishToJson(_finish('101'))]);
      timing.failFinishSavesWith = const PostgrestException(
        message: 'refused',
        code: '42501',
      );
      await open(tester);
      expect(find.textContaining('on this phone'), findsWidgets);
      await finalize(tester);
      expect(find.byType(AlertDialog), findsNothing);
      expect(rc.calls, isEmpty);
      await tester.drag(find.byType(ListView), const Offset(0, 800));
      await tester.pumpAndSettle();
      expect(find.text('Sail 101 needs review'), findsOneWidget);
      timing.failFinishSavesWith = null;
      await tester.ensureVisible(find.text('Retry'));
      await tester.pump();
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(
        timing.finishes.single.finishTimestamp,
        _finish('101').finishTimestamp,
      );
      expect(timing.finishes.single.id, 'finish-101');
      expect(find.text('Sail 101 needs review'), findsNothing);
      await finalize(tester);
      expect(find.text('FINALIZE'), findsOneWidget);
    },
  );

  testWidgets('a race abandoned during the prompt cannot be finalized', (
    tester,
  ) async {
    await open(tester);
    await finalize(tester);
    await rc.abandonRace('event', 'Fog');
    await tester.tap(find.text('DNF & FINALIZE'));
    await tester.pumpAndSettle();
    expect(timing.finishes, isEmpty);
    expect(rc.session.status, RaceSessionStatus.abandoned);
    expect(rc.calls, isNot(contains('finalize')));
  });

  testWidgets('a phone can pick from a large fleet without overflow', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 560));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    fleet = List.generate(36, (i) => _boat('${100 + i}'));
    await open(tester, scoring: true);
    await tester.tap(find.text('FINISH'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('135'));
    await tester.pump();
    await tester.tap(find.text('135'));
    await tester.pump();
    expect(timing.finishes.single.sailNumber, '135');
    expect(timing.finishes.single.boatCheckinId, 'entry-135');
  });
}
