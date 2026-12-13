import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/race_day_providers.dart';
import 'package:mpyc_raceday/features/crew/presentation/mobile/crew_home_screen.dart';
import 'package:mpyc_raceday/features/water_checkin/data/water_checkin_service.dart';
import 'package:mpyc_raceday/features/water_checkin/presentation/water_checkin_providers.dart';
import 'package:mpyc_raceday/features/weather/presentation/live_weather_providers.dart';
import 'package:raceday_domain/data.dart';

void main() {
  for (final (status, label) in [
    (null, 'No active race'),
    (RaceSessionStatus.startPending, 'Start pending'),
    (RaceSessionStatus.running, 'RACING'),
    (RaceSessionStatus.abandoned, 'Race Abandoned'),
    (RaceSessionStatus.finalized, 'Race Complete'),
  ]) {
    testWidgets('Crew Home shows $label with boat and checkout controls', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(390, 730));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final now = DateTime.now();
      final onWater = status == RaceSessionStatus.running;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            liveWeatherProvider.overrideWithValue(const AsyncData(null)),
            currentUidProvider.overrideWithValue('crew'),
            currentClubIdProvider.overrideWithValue(null),
            if (onWater)
              myWaterCheckinProvider.overrideWithValue(
                WaterCheckin(
                  id: 'water',
                  clubId: 'club',
                  userId: 'crew',
                  memberName: 'Demo Crew',
                  role: 'crew',
                  sessionDate: '2026-12-13',
                  status: 'on_water',
                  checkedInAt: now,
                ),
              ),
            myProfileProvider.overrideWith(
              (ref) => Stream.value(
                const UserProfile(
                  clubId: 'club',
                  userId: 'crew',
                  displayName: 'Demo Crew',
                  boatLabel: 'Sea Glass',
                  boatPosition: 'Bow',
                ),
              ),
            ),
            todaysEventProvider.overrideWithValue(
              AsyncData(
                status == null
                    ? null
                    : RaceEvent(
                        id: 'race',
                        clubId: 'club',
                        eventDate: now,
                        name: 'Demo Race',
                        sessionStatus: status,
                        startedAt: status == RaceSessionStatus.startPending
                            ? null
                            : now.subtract(const Duration(minutes: 75)),
                      ),
              ),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: CrewHomeScreen())),
        ),
      );
      await tester.pump();
      expect(find.text(label), findsOneWidget);
      expect(find.text('Bow • Sea Glass'), findsOneWidget);
      expect(
        find.text(
          onWater ? 'Check Out — Back Ashore' : 'Check In — Going On Water',
        ),
        findsOneWidget,
      );
      if (onWater) {
        expect(find.textContaining('1:15:'), findsOneWidget);
        await tester.binding.setSurfaceSize(const Size(320, 570));
        await tester.pump();
        await tester.ensureVisible(find.text('Racing Rules'));
        await tester.pumpAndSettle();
        expect(find.text('Racing Rules').hitTestable(), findsOneWidget);
      }
      expect(find.text('Racing Rules'), findsOneWidget);
      expect(find.text('Report Incident / Protest'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
