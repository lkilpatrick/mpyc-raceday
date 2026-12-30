import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mpyc_raceday/core/clock.dart';
import 'package:mpyc_raceday/features/app_mode/application/mode_access.dart';
import 'package:mpyc_raceday/features/app_mode/data/app_mode.dart';
import 'package:mpyc_raceday/features/crew_assignment/domain/crew_assignment_repository.dart';
import 'package:mpyc_raceday/features/crew_assignment/presentation/crew_assignment_formatters.dart';
import 'package:mpyc_raceday/features/crew_assignment/presentation/crew_assignment_providers.dart';
import 'package:mpyc_raceday/features/crew_assignment/presentation/mobile/full_calendar_screen.dart';
import 'package:mpyc_raceday/features/crew_assignment/presentation/web/event_management_page.dart';
import 'package:mpyc_raceday/features/crew_assignment/presentation/web/season_calendar_page.dart';
import 'package:mpyc_raceday/features/home/presentation/mobile/more_screen.dart';
import 'package:mpyc_raceday/mobile/mobile_router.dart';

final _events = [
  RaceEvent(
    id: 'a',
    name: 'January race',
    date: DateTime(2027, 1, 10),
    seriesId: 'one',
    seriesName: 'Chowder Cup',
    startTime: const TimeOfDay(hour: 14, minute: 0),
    location: 'Clubhouse',
    status: EventStatus.scheduled,
  ),
  RaceEvent(
    id: 'b',
    name: 'Visiting fleet (FYI only)',
    date: DateTime(2027, 1, 10),
    seriesId: 'two',
    seriesName: 'Nationals',
    status: EventStatus.scheduled,
  ),
  RaceEvent(
    id: 'c',
    name: 'Regatta with a long title and race committee details',
    date: DateTime(2027, 7, 17),
    seriesId: 'two',
    seriesName: 'Nationals',
    status: EventStatus.scheduled,
    location: 'Yacht club',
    description: 'All classes',
    rcFleet: 'Fleet A',
    contact: 'Regatta office',
    raceCommittee: 'Committee',
    extraInfo: 'Meet at the dock before the skippers meeting',
    notes: 'Bring a radio and the course book',
  ),
];

Future<void> _show(
  WidgetTester tester,
  Widget screen,
  Size size, {
  DateTime? today,
  List<RaceEvent>? events,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(() => today ?? DateTime(2026, 12, 29)),
        upcomingEventsProvider.overrideWith(
          (ref) => Stream.value(events ?? _events),
        ),
      ],
      child: MaterialApp(home: Scaffold(body: screen)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('an empty month opens on the closest upcoming event', () {
    final now = DateTime(2026, 12, 29);
    expect(calendarMonth(_events.reversed, now), DateTime(2027, 1));
    expect(calendarMonth([], now), DateTime(2026, 12));
    expect(calendarMonth(_events, DateTime(2027, 1, 31)), DateTime(2027, 1));
    expect(calendarMonth(_events, DateTime(2028, 2, 1)), DateTime(2028, 2));
    expect(calendarSeries(_events), ['Chowder Cup', 'Nationals']);
  });

  testWidgets('phone shows real series, start time and both events on a day', (
    tester,
  ) async {
    await _show(tester, const FullCalendarScreen(), const Size(360, 640));
    expect(find.text('January 2027'), findsOneWidget);
    // The first is Friday. The tenth should appear in the Sunday column.
    expect(tester.getCenter(find.text('10')).dx, lessThan(360 / 7));
    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();
    expect(find.text('January race'), findsOneWidget);
    expect(find.text('Visiting fleet (FYI only)'), findsOneWidget);
    expect(find.textContaining('2:00 PM'), findsOneWidget);
    expect(find.textContaining('Time not listed'), findsOneWidget);
    Navigator.of(tester.element(find.text('January race'))).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('All series'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chowder Cup').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('10'));
    await tester.pumpAndSettle();
    expect(find.text('January race'), findsOneWidget);
    expect(find.text('Visiting fleet (FYI only)'), findsNothing);
  });

  testWidgets(
    'a crew member can open a race from More and return to the month',
    (tester) async {
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: MoreScreen()),
          ),
          ...mobileRouter.configuration.routes.whereType<GoRoute>().where(
            (route) => route.path.startsWith('/schedule'),
          ),
        ],
      );
      addTearDown(router.dispose);
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 29)),
            effectiveAppModeProvider.overrideWithValue(AppMode.crew),
            upcomingEventsProvider.overrideWith((ref) => Stream.value(_events)),
            myMemberIdProvider.overrideWith((ref) => Stream.value(null)),
            eventDetailProvider('a').overrideWith(
              (ref) => Stream.value(EventDetailData(event: _events.first)),
            ),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      for (final label in ['Season Calendar', '10', 'January race']) {
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }
      expect(find.text('Event Detail'), findsOneWidget);
      expect(find.textContaining('2:00 PM'), findsOneWidget);
      expect(find.text('Clubhouse'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('January 2027'), findsOneWidget);
      expect(find.text('January race'), findsNothing);
    },
  );

  testWidgets('phone November has exactly 30 dates after clocks change', (
    tester,
  ) async {
    await _show(
      tester,
      const FullCalendarScreen(),
      const Size(360, 680),
      today: DateTime(2027, 11),
    );
    for (var i = 1; i <= 30; i++) {
      expect(find.text('$i'), findsOneWidget);
    }
  });

  testWidgets('web calendar can return to today and navigate year boundaries', (
    tester,
  ) async {
    await _show(tester, const SeasonCalendarPage(), const Size(1024, 540));
    expect(find.text('January 2027'), findsOneWidget);
    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('December 2026'), findsOneWidget);
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('January 2027'), findsOneWidget);
    await tester.tap(find.text('January race').first);
    // Allow the day cell's double-tap-to-add recognizer to expire.
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('Clubhouse'), findsOneWidget);
    expect(find.text('2:00 PM'), findsOneWidget);
  });

  testWidgets('web event details fit a short desktop window', (tester) async {
    await _show(
      tester,
      const SeasonCalendarPage(),
      const Size(1024, 480),
      today: DateTime(2027, 7),
    );
    await tester.tap(find.text(_events.last.name).first);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
  });

  testWidgets('Race Events filters on the current club series', (tester) async {
    await _show(
      tester,
      const EventManagementPage(),
      const Size(1350, 780),
      events: [
        for (final e in _events)
          e.copyWith(date: DateTime.now().add(const Duration(days: 20))),
      ],
    );
    await tester.tap(find.text('All Series'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chowder Cup').last);
    await tester.pumpAndSettle();
    expect(find.text('January race'), findsOneWidget);
    expect(find.text('Visiting fleet (FYI only)'), findsNothing);
  });
}
