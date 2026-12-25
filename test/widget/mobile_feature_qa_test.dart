import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mpyc_raceday/core/backend_providers.dart';
import 'package:mpyc_raceday/core/offline/offline_store.dart';
import 'package:mpyc_raceday/core/race_day_providers.dart';
import 'package:mpyc_raceday/features/auth/data/auth_providers.dart';
import 'package:mpyc_raceday/features/auth/data/models/member.dart';
import 'package:mpyc_raceday/features/boat_checkin/data/models/boat_checkin.dart';
import 'package:mpyc_raceday/features/boat_checkin/presentation/boat_checkin_providers.dart';
import 'package:mpyc_raceday/features/crew/presentation/mobile/crew_home_screen.dart';
import 'package:mpyc_raceday/features/crew/presentation/mobile/crew_profile_screen.dart';
import 'package:mpyc_raceday/features/racing_rules/presentation/mobile/rule_detail_screen.dart';
import 'package:mpyc_raceday/features/racing_rules/presentation/mobile/rules_home_screen.dart';
import 'package:mpyc_raceday/features/racing_rules/presentation/mobile/situation_advisor_screen.dart';
import 'package:mpyc_raceday/features/rc_race/data/models/race_session.dart';
import 'package:mpyc_raceday/features/rc_race/presentation/mobile/rc_race_history_screen.dart';
import 'package:mpyc_raceday/features/rc_race/presentation/mobile/steps/rc_review_step.dart';
import 'package:mpyc_raceday/features/rc_race/presentation/mobile/steps/rc_scoring_step.dart';
import 'package:mpyc_raceday/features/rc_race/presentation/rc_race_providers.dart';
import 'package:mpyc_raceday/features/skipper/presentation/mobile/racing_rules_reference_screen.dart';
import 'package:mpyc_raceday/features/skipper/presentation/mobile/skipper_profile_screen.dart';
import 'package:mpyc_raceday/features/timing/data/models/timing_models.dart';
import 'package:mpyc_raceday/features/timing/presentation/timing_providers.dart';
import 'package:mpyc_raceday/features/weather/presentation/live_weather_providers.dart';
import 'package:raceday_domain/data.dart' as domain;
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/race_control_fakes.dart';
import '../helpers/timing_fakes.dart';

class _InMemoryProfileRepository implements domain.ProfileRepository {
  domain.UserProfile? current;
  final _changes = StreamController<domain.UserProfile?>.broadcast();

  @override
  Stream<domain.UserProfile?> watchMyProfile(String clubId) async* {
    yield current;
    yield* _changes.stream;
  }

  @override
  Stream<List<domain.UserProfile>> watchProfiles(
    String clubId, {
    String? boatId,
  }) async* {
    yield [?current];
  }

  @override
  Future<void> saveMyProfile(domain.UserProfile profile) async {
    current = profile;
    _changes.add(profile);
  }
}

void main() => registerMobileFeatureQaTests();

void registerMobileFeatureQaTests() {
  testWidgets(
    'RC Race History shows finalized Clubspot-ready and abandoned races',
    (tester) async {
      String? pushedRoute;
      final sessions = [
        RaceSession(
          id: 'fin-1',
          name: 'December Series Race 1',
          date: DateTime(2026, 12, 5),
          status: RaceSessionStatus.finalized,
          courseNumber: '29',
          courseName: 'Bay Loop',
          clubspotReady: true,
        ),
        RaceSession(
          id: 'abn-1',
          name: 'December Series Race 2',
          date: DateTime(2026, 12, 12),
          status: RaceSessionStatus.abandoned,
          courseNumber: '14',
          courseName: 'Monterey Triangle',
          abandonedReason: 'Too little wind',
        ),
      ];

      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const RcRaceHistoryScreen(),
          ),
          GoRoute(
            path: '/rc-race/:id',
            builder: (_, state) {
              pushedRoute = state.uri.toString();
              return Scaffold(body: Text('Race detail ${state.pathParameters['id']}'));
            },
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            finalizedSessionsProvider.overrideWith((_) async => sessions),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('December Series Race 1'), findsOneWidget);
      expect(find.text('CLUBSPOT READY'), findsOneWidget);
      expect(find.text('December Series Race 2'), findsOneWidget);
      expect(find.text('Abandoned'), findsOneWidget);

      await tester.tap(find.text('December Series Race 1'));
      await tester.pumpAndSettle();
      expect(pushedRoute, '/rc-race/fin-1');
    },
  );

  testWidgets(
    'Scoring auto-advances to review when every checked-in boat is scored',
    (tester) async {
      final session = RaceSession(
        id: 'evt-score',
        name: 'Winter Race 1',
        date: DateTime(2026, 12, 13),
        status: RaceSessionStatus.scoring,
        raceStartId: 'start-1',
        startTime: DateTime.now().subtract(const Duration(minutes: 25)),
        startMethod: 'manual',
      );
      final rcRepo = FakeRcRaceRepository(session);
      final timing = FakeTimingRepository();
      final checkins = [
        BoatCheckin(
          id: 'c1',
          eventId: 'evt-score',
          boatId: 'b1',
          sailNumber: '101',
          boatName: 'Sea Glass',
          skipperName: 'Alex Sailor',
          boatClass: 'Santana 22',
          checkedInAt: DateTime(2026, 12, 13, 12),
          checkedInBy: 'skipper',
          crewCount: 3,
          safetyEquipmentVerified: true,
        ),
      ];
      final finishes = [
        FinishRecord(
          id: 'f1',
          raceStartId: 'start-1',
          sailNumber: '101',
          boatName: 'Sea Glass',
          finishTimestamp: DateTime.now(),
          elapsedSeconds: 1500,
          letterScore: LetterScore.finished,
          position: 1,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            offlineStoreProvider.overrideWithValue(MemoryOfflineStore()),
            rcRaceRepositoryProvider.overrideWithValue(rcRepo),
            timingRepositoryProvider.overrideWithValue(timing),
            eventCheckinsProvider('evt-score').overrideWith(
              (_) => Stream.value(checkins),
            ),
            finishRecordsProvider('start-1').overrideWith(
              (_) => Stream.value(finishes),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(body: RcScoringStep(session: session)),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();

      expect(rcRepo.calls, contains('updateStatus:review'));
      expect(rcRepo.session.status, RaceSessionStatus.review);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'Review shows summary, DNF-finalizes unfinished boats, and marks Clubspot ready',
    (tester) async {
      final initialSession = RaceSession(
        id: 'evt-review',
        name: 'Winter Race 2',
        date: DateTime(2026, 12, 13),
        status: RaceSessionStatus.review,
        courseNumber: '29',
        courseName: 'Bay Loop',
        raceStartId: 'start-2',
        startTime: DateTime(2026, 12, 13, 13, 0, 0),
        startMethod: 'manual',
      );
      final rcRepo = FakeRcRaceRepository(initialSession);
      final timing = FakeTimingRepository();
      final checkins = [
        BoatCheckin(
          id: 'c1',
          eventId: 'evt-review',
          boatId: 'b1',
          sailNumber: '101',
          boatName: 'Sea Glass',
          skipperName: 'Alex Sailor',
          boatClass: 'Santana 22',
          checkedInAt: DateTime(2026, 12, 13, 12),
          checkedInBy: 'skipper',
          crewCount: 3,
          safetyEquipmentVerified: true,
        ),
        BoatCheckin(
          id: 'c2',
          eventId: 'evt-review',
          boatId: 'b2',
          sailNumber: '202',
          boatName: 'Kelp Cutter',
          skipperName: 'Pat Helm',
          boatClass: 'Shields',
          checkedInAt: DateTime(2026, 12, 13, 12),
          checkedInBy: 'skipper',
          crewCount: 4,
          safetyEquipmentVerified: true,
        ),
      ];
      final initialFinishes = [
        FinishRecord(
          id: 'f1',
          raceStartId: 'start-2',
          sailNumber: '101',
          boatName: 'Sea Glass',
          finishTimestamp: DateTime(2026, 12, 13, 13, 25, 0),
          elapsedSeconds: 1500,
          letterScore: LetterScore.finished,
          position: 1,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            offlineStoreProvider.overrideWithValue(MemoryOfflineStore()),
            rcRaceRepositoryProvider.overrideWithValue(rcRepo),
            timingRepositoryProvider.overrideWithValue(timing),
            eventCheckinsProvider('evt-review').overrideWith(
              (_) => Stream.value(checkins),
            ),
            finishRecordsProvider('start-2').overrideWith(
              (_) => Stream.value(initialFinishes),
            ),
            sessionByIdProvider('evt-review').overrideWith(
              (_) => rcRepo.watchSession('evt-review'),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (_, ref, _) {
                  final live = ref
                      .watch(sessionByIdProvider('evt-review'))
                      .value;
                  return RcReviewStep(session: live ?? initialSession);
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Race Summary'), findsOneWidget);
      expect(find.text('Manual Override'), findsOneWidget);
      expect(find.text('25:00'), findsOneWidget);

      final notesField = find.byType(TextField);
      await tester.ensureVisible(notesField);
      await tester.enterText(notesField, 'Clean westerly 12 kt');

      final finalizeBtn = find.text('Finalize Results');
      await tester.ensureVisible(finalizeBtn);
      await tester.pump();
      await tester.tap(finalizeBtn);
      await tester.pumpAndSettle();

      expect(find.text('DNF & FINALIZE'), findsOneWidget);
      expect(find.textContaining('202'), findsWidgets);
      await tester.tap(find.text('DNF & FINALIZE'));
      await tester.pumpAndSettle();

      expect(rcRepo.calls, contains('finalize'));
      expect(rcRepo.session.status, RaceSessionStatus.finalized);
      expect(rcRepo.session.clubspotReady, isTrue);
      expect(rcRepo.session.notes, 'Clean westerly 12 kt');
      expect(
        timing.finishes.any(
          (f) => f.sailNumber == '202' && f.letterScore == LetterScore.dnf,
        ),
        isTrue,
      );
      // Scroll back to top of review list to verify finalized banners
      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      expect(find.text('Results Finalized'), findsOneWidget);
      expect(find.text('Ready for Clubspot Export'), findsOneWidget);
    },
  );

  testWidgets(
    'Skipper and Crew profiles save boat and position and persist on reopen',
    (tester) async {
      final profileRepo = _InMemoryProfileRepository();
      const fleet = [
        domain.Boat(
          id: 'boat-1',
          clubId: 'mpyc',
          sailNumber: '42',
          boatName: 'Sea Glass',
          boatClass: 'Santana 22',
        ),
        domain.Boat(
          id: 'boat-2',
          clubId: 'mpyc',
          sailNumber: '88',
          boatName: 'Fog Runner',
          boatClass: 'Shields',
        ),
      ];
      final member = Member(
        id: 'm1',
        firstName: 'Alex',
        lastName: 'Sailor',
        email: 'alex@example.com',
        mobileNumber: '',
        memberNumber: '123',
        membershipStatus: 'active',
        membershipCategory: 'regular',
        memberTags: const [],
        clubspotId: '',
        roles: const [MemberRole.skipper, MemberRole.crew],
        lastSynced: DateTime(2026, 12, 13),
        emergencyContact: const EmergencyContact(name: '', phone: ''),
      );

      final overrides = [
        currentUidProvider.overrideWithValue('u1'),
        currentClubIdProvider.overrideWithValue('mpyc'),
        currentUserProvider.overrideWith((_) => Stream.value(member)),
        profileRepositoryProvider.overrideWithValue(profileRepo),
        activeBoatsProvider.overrideWith((_) => Stream.value(fleet)),
        liveWeatherProvider.overrideWithValue(const AsyncData(null)),
        todaysEventProvider.overrideWithValue(const AsyncData(null)),
      ];

      // 1) Skipper profile save & reload (pushed onto a root so pop() stays valid)
      Future<void> openScreen(Widget screen, String keyName) async {
        await tester.pumpWidget(
          ProviderScope(
            key: ValueKey(keyName),
            overrides: overrides,
            child: MaterialApp(
              home: Builder(
                builder: (ctx) => Scaffold(
                  body: Center(
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(ctx).push(
                        MaterialPageRoute<void>(builder: (_) => screen),
                      ),
                      child: const Text('Open'),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();
      }

      await openScreen(const SkipperProfileScreen(), 'skipper-1');

      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Sea Glass').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save Profile'));
      await tester.pumpAndSettle();
      expect(profileRepo.current?.boatId, 'boat-1');
      expect(profileRepo.current?.sailNumber, '42');

      // Reopen SkipperProfileScreen and verify saved boat is restored
      await openScreen(const SkipperProfileScreen(), 'skipper-2');
      expect(find.textContaining('Sea Glass'), findsOneWidget);

      // 2) Crew profile save & reload + Crew Home badge
      await openScreen(const CrewProfileScreen(), 'crew-1');

      final dropdowns = find.byType(DropdownButtonFormField<String>);
      expect(dropdowns, findsNWidgets(2));
      await tester.tap(dropdowns.at(0));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Fog Runner').last);
      await tester.pumpAndSettle();

      await tester.tap(dropdowns.at(1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bow').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save Profile'));
      await tester.pumpAndSettle();
      expect(profileRepo.current?.boatId, 'boat-2');
      expect(profileRepo.current?.boatPosition, 'Bow');

      // Reopen CrewProfileScreen and verify saved boat & position are restored
      await openScreen(const CrewProfileScreen(), 'crew-2');
      expect(find.textContaining('Fog Runner'), findsOneWidget);
      expect(find.text('Bow'), findsOneWidget);

      // Crew Home renders saved boat & position badge
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...overrides,
            myProfileProvider.overrideWith(
              (_) => profileRepo.watchMyProfile('mpyc'),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: CrewHomeScreen())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Bow • Fog Runner'), findsOneWidget);
    },
  );

  testWidgets(
    'Rules quick ref, searchable rulebook, and Situation Advisor preserve back navigation',
    (tester) async {
      SharedPreferences.setMockInitialValues({});

      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const RacingRulesReferenceScreen(),
          ),
          GoRoute(
            path: '/rules',
            builder: (_, _) => const RulesHomeScreen(),
          ),
          GoRoute(
            path: '/rules/advisor',
            builder: (_, _) => const SituationAdvisorScreen(),
          ),
          GoRoute(
            path: '/rules/detail/:ruleNumber',
            builder: (_, state) => RuleDetailScreen(
              ruleNumber: state.pathParameters['ruleNumber']!,
            ),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            liveWeatherProvider.overrideWithValue(const AsyncData(null)),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      // Quick reference shows corrected RRS 26 timing (5-4-1-0)
      await tester.scrollUntilVisible(
        find.textContaining('Warning signal (5 min)'),
        250,
      );
      expect(
        find.textContaining('Warning signal (5 min), Preparatory signal (4 min)'),
        findsOneWidget,
      );

      // Jump back to top and open searchable rulebook
      await tester.drag(find.byType(ListView), const Offset(0, 1200));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Search Rulebook'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'port');
      await tester.pumpAndSettle();
      expect(find.textContaining('Rule 10'), findsWidgets);

      await tester.tap(find.textContaining('Rule 10').first);
      await tester.pumpAndSettle();
      expect(find.text('Rule 10'), findsWidgets);

      // Back from RuleDetailScreen returns to RulesHomeScreen, then back to quick ref
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Racing Rules'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();

      // Open Situation Advisor and walk through full 4-step decision tree
      await tester.tap(find.text('Situation Advisor'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Crossing'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next').first);
      await tester.pumpAndSettle();

      // Step 2: pick starboard tack option
      await tester.tap(find.textContaining('Your boat (you had right of way)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next').at(1));
      await tester.pumpAndSettle();

      // Step 3: mark Contact occurred and show results
      await tester.tap(find.text('Contact occurred'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Show Results').hitTestable());
      await tester.pumpAndSettle();

      expect(find.textContaining('Rule 14'), findsWidgets);
      final viewRule = find.text('View full rule').first;
      await tester.ensureVisible(viewRule);
      await tester.tap(viewRule);
      await tester.pumpAndSettle();

      // Verify push navigation kept back button intact
      expect(find.byTooltip('Back'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Situation Advisor'), findsOneWidget);
    },
  );
}
