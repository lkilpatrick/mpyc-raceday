import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/rc_race/application/race_control.dart';
import 'package:mpyc_raceday/features/rc_race/data/models/race_session.dart';
import 'package:mpyc_raceday/features/rc_race/presentation/cancel_and_reset.dart';
import 'package:mpyc_raceday/features/timing/presentation/timing_providers.dart';

import '../helpers/race_control_fakes.dart';
import '../helpers/timing_fakes.dart';

void main() {
  testWidgets('Keep race leaves the run intact, reset honors check-in choice', (
    tester,
  ) async {
    final sessions = FakeRcRaceRepository(
      testSession(status: RaceSessionStatus.running),
    );
    final broadcasts = FakeBroadcasts();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          timingRepositoryProvider.overrideWithValue(FakeTimingRepository()),
          ...raceControlOverrides(
            sessions: sessions,
            broadcasts: broadcasts,
            demo: FakeDemoFleet(),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () =>
                      confirmCancelAndReset(context, ref, sessions.session),
                  child: const Text('Reset'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    Future<void> tap(Finder target) async {
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Reset'));
    await tap(find.text('Keep race'));
    expect(sessions.calls, isEmpty);
    expect(broadcasts.sent, isEmpty);
    await tap(find.text('Reset'));
    final checkbox = find.byKey(const Key('reset_clear_checkins'));
    expect(tester.widget<CheckboxListTile>(checkbox).value, isFalse);
    await tap(checkbox);
    await tap(find.byKey(const Key('confirm_cancel_reset')));
    expect(sessions.calls, [
      'abandon:${RaceControl.cancelReason}',
      'reset+checkins',
    ]);
    expect(sessions.session.status, RaceSessionStatus.setup);
    expect(find.text('Race cancelled and reset to Setup'), findsOneWidget);
  });
}
