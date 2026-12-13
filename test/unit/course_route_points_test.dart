import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:mpyc_raceday/features/courses/data/models/course_config.dart';
import 'package:mpyc_raceday/features/courses/data/models/mark.dart';
import 'package:mpyc_raceday/features/courses/presentation/widgets/course_map_widget.dart';

void main() {
  test('expanded course map draws MY1 to C to the explicit X finish', () {
    const course = CourseConfig(
      id: 'course-29',
      courseNumber: '29',
      courseName: 'Course 29',
      marks: [
        CourseMark(
          markId: 'C',
          markName: 'C',
          order: 1,
          rounding: MarkRounding.port,
        ),
      ],
      distanceNm: 3,
      windDirectionBand: 'NW',
      windDirMin: 295,
      windDirMax: 320,
      finishLocation: 'mark_x',
      finishType: 'club_mark',
      finishMarkId: 'X',
    );
    const marks = [
      Mark(
        id: 'start',
        code: '1',
        name: 'MY1',
        type: 'government',
        latitude: 36.6,
        longitude: -121.9,
      ),
      Mark(
        id: 'round',
        code: 'C',
        name: 'C',
        type: 'permanent',
        latitude: 36.62,
        longitude: -121.91,
      ),
      Mark(
        id: 'finish',
        code: 'X',
        name: 'X',
        type: 'permanent',
        latitude: 36.61,
        longitude: -121.89,
      ),
    ];

    expect(courseRoutePoints(course, marks), const [
      LatLng(36.6, -121.9),
      LatLng(36.62, -121.91),
      LatLng(36.61, -121.89),
    ]);
  });
}
