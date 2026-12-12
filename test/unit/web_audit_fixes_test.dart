import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/auth/data/models/member.dart';
import 'package:mpyc_raceday/features/crew_assignment/domain/crew_assignment_repository.dart';
import 'package:mpyc_raceday/features/crew_assignment/presentation/crew_assignment_formatters.dart';
import 'package:mpyc_raceday/web/navigation/web_sidebar.dart';

RaceEvent _event(DateTime date, {EventStatus status = EventStatus.scheduled}) {
  return RaceEvent(
    id: 'ev',
    name: 'Race',
    date: date,
    seriesId: 's',
    seriesName: 'Series',
    status: status,
  );
}

void main() {
  group('isPastEvent', () {
    final now = DateTime(2026, 12, 12, 15, 30);

    test('earlier today is not past', () {
      expect(isPastEvent(_event(DateTime(2026, 12, 12, 9)), now: now), isFalse);
    });

    test('yesterday is past', () {
      expect(isPastEvent(_event(DateTime(2026, 12, 11, 18)), now: now), isTrue);
    });

    test('a past scheduled event is not labelled Scheduled', () {
      expect(
        eventDisplayStatus(_event(DateTime(2026, 1, 7)), now: now),
        'Past (not closed)',
      );
      expect(
        eventDisplayStatus(
          _event(DateTime(2026, 1, 7), status: EventStatus.completed),
          now: now,
        ),
        'Completed',
      );
      expect(eventDisplayStatus(_event(DateTime(2027, 1, 7)), now: now), 'Scheduled');
    });
  });

  group('web sidebar', () {
    const previouslyUnlinked = [
      '/checklists-history',
      '/checklists-compliance',
      '/maintenance-manage',
      '/maintenance-schedule',
      '/maintenance-reports',
      '/fleet-broadcasts',
      '/event-checkins',
      '/weather-analytics',
    ];

    test('every page has a sidebar link', () {
      final routes = webNavItems.map((i) => i.route).toSet();
      for (final r in previouslyUnlinked) {
        expect(routes, contains(r), reason: '$r has no sidebar entry');
      }
    });

    testWidgets('RC chair sees the new links', (tester) async {
      tester.view.physicalSize = const Size(1440, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 260,
              child: WebSidebar(
                activeRoute: '/maintenance-schedule',
                isCollapsed: false,
                onSelected: (_) {},
                userRoles: const [MemberRole.rcChair],
              ),
            ),
          ),
        ),
      );
      expect(find.text('Completion History'), findsOneWidget);
      expect(find.text('Weather Analytics'), findsOneWidget);
      expect(find.text('Fleet Broadcasts'), findsOneWidget);
      expect(find.text('Event Check-Ins'), findsOneWidget);
      expect(find.text('Members'), findsNothing);
    });
  });
}
