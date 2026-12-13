import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/courses/data/models/course_config.dart';
import 'package:mpyc_raceday/features/courses/data/models/mark.dart';
import 'package:mpyc_raceday/features/courses/data/models/mark_distance.dart';
import 'package:mpyc_raceday/features/courses/presentation/courses_providers.dart';
import 'package:mpyc_raceday/features/courses/presentation/web/course_sheet_page.dart';
import 'package:mpyc_raceday/features/courses/presentation/widgets/course_map_widget.dart';
import 'package:mpyc_raceday/features/weather/data/models/live_weather.dart';
import 'package:mpyc_raceday/features/weather/presentation/live_weather_providers.dart';

void main() {
  testWidgets(
    'CourseSheetPage preloads marks and renders them on first course click',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const course = CourseConfig(
        id: 'course_5',
        courseNumber: '5',
        courseName: 'Course 5',
        marks: [
          CourseMark(
            markId: '1',
            markName: '1',
            order: 1,
            rounding: MarkRounding.port,
            isStart: true,
          ),
          CourseMark(
            markId: 'X',
            markName: 'X',
            order: 2,
            rounding: MarkRounding.port,
          ),
          CourseMark(
            markId: '4',
            markName: '4',
            order: 3,
            rounding: MarkRounding.port,
          ),
          CourseMark(
            markId: 'M',
            markName: 'M',
            order: 4,
            rounding: MarkRounding.port,
          ),
          CourseMark(
            markId: '1',
            markName: '1',
            order: 5,
            rounding: MarkRounding.port,
            isFinish: true,
          ),
        ],
        distanceNm: 7.1,
        windDirectionBand: 'S_SW',
        windDirMin: 200,
        windDirMax: 260,
        finishLocation: 'committee_boat',
      );

      final marksCompleter = Completer<List<Mark>>();
      var marksRequested = false;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            liveWeatherProvider.overrideWithValue(
              const AsyncValue<LiveWeather?>.data(null),
            ),
            allCoursesProvider.overrideWith((ref) => Stream.value([course])),
            coursesGroupedByWindProvider.overrideWith(
              (ref) => [
                (group: WindGroup.all.first, courses: [course]),
              ],
            ),
            marksProvider.overrideWith((ref) {
              marksRequested = true;
              return marksCompleter.future;
            }),
            markDistancesProvider.overrideWith(
              (ref) async => const <MarkDistance>[],
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: CourseSheetPage()),
          ),
        ),
      );
      await tester.pump();

      // Preloaded before the user clicks any course.
      expect(marksRequested, isTrue);

      // Click the course row once while marks are still loading.
      await tester.tap(find.text('5').first);
      await tester.pump();
      expect(find.text('Course 5'), findsOneWidget);
      expect(find.byType(CourseMapWidget), findsOneWidget);

      // Once marks finish loading, the open dialog updates immediately on
      // the first click without needing to close and reopen.
      marksCompleter.complete(const [
        Mark(
          id: '1',
          name: '1',
          type: 'permanent',
          latitude: 36.605,
          longitude: -121.889,
        ),
        Mark(
          id: 'X',
          name: 'X',
          type: 'permanent',
          latitude: 36.615,
          longitude: -121.895,
        ),
        Mark(
          id: '4',
          name: '4',
          type: 'permanent',
          latitude: 36.635,
          longitude: -121.875,
        ),
        Mark(
          id: 'M',
          name: 'M',
          type: 'permanent',
          latitude: 36.625,
          longitude: -121.905,
        ),
      ]);
      await tester.pump();

      final mapWidget = tester.widget<CourseMapWidget>(
        find.byType(CourseMapWidget),
      );
      expect(mapWidget.marks, hasLength(4));
      expect(
        mapWidget.marks.map((m) => m.id),
        containsAll(['1', 'X', '4', 'M']),
      );
    },
  );
}
