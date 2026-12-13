import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/courses/data/models/course_config.dart';

void main() {
  test('courseLabel drops a name that only repeats the number', () {
    expect(courseLabel('1', 'Course 1'), 'Course 1');
    expect(
      courseLabel('12', 'Windward-Leeward'),
      'Course 12 — Windward-Leeward',
    );
    expect(courseLabel(null, 'Course 1'), 'Course 1');
    expect(courseLabel('3', null), 'Course 3');
    expect(courseLabel(null, null), 'Not set');
  });
}
