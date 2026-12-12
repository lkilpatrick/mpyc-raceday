import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/app_config.dart';
import 'package:mpyc_raceday/core/backend_providers.dart';
import 'package:mpyc_raceday/features/app_mode/presentation/mobile/rc_home_screen.dart';
import 'package:mpyc_raceday/features/app_mode/presentation/mobile/rc_timing_screen.dart';
import 'package:mpyc_raceday/features/rc_race/data/models/race_session.dart';
import 'package:mpyc_raceday/features/rc_race/presentation/rc_live_providers.dart';
import 'package:mpyc_raceday/features/rc_race/presentation/rc_race_providers.dart';

void main() {
  for (final screen in [const RcHomeScreen(), const RcTimingScreen()]) {
    testWidgets('$screen follows live sessions and gates demo controls', (
      tester,
    ) async {
      final feed = StreamController<RaceSession?>();
      addTearDown(feed.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            todaysSessionProvider.overrideWith((ref) => feed.stream),
            rcLivePositionsProvider(
              'race-1',
            ).overrideWith((ref) => const Stream.empty()),
            rcMarksProvider.overrideWith((ref) => const Stream.empty()),
          ],
          child: MaterialApp(home: Scaffold(body: screen)),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      feed.add(null);
      await tester.pump();
      await tester.pump();
      expect(find.text('No race event today'), findsOneWidget);
      expect(
        find.text(screen is RcTimingScreen ? 'Create Demo Race' : 'Demo'),
        AppConfig.useSupabase ? findsNothing : findsOneWidget,
      );
      for (final status in [
        RaceSessionStatus.running,
        RaceSessionStatus.scoring,
      ]) {
        feed.add(
          RaceSession(
            id: 'race-1',
            name: 'Test regatta',
            date: DateTime(2026),
            status: status,
            isDemo: true,
          ),
        );
        await tester.pump();
        await tester.pump();
        expect(find.text('Test regatta'), findsOneWidget);
        expect(find.text(status.label), findsOneWidget);
        if (screen is RcHomeScreen) {
          expect(
            find.text('Reset Demo Race'),
            AppConfig.useSupabase ? findsNothing : findsOneWidget,
          );
        }
      }
      feed.addError(StateError('offline'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Test regatta'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }

  if (AppConfig.useSupabase) {
    testWidgets('no club never falls back to a Firebase demo', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [currentClubProvider.overrideWith((ref) async => null)],
          child: const MaterialApp(home: Scaffold(body: RcTimingScreen())),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('Create Demo Race'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
