import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/rc_race/data/models/race_session.dart';
import 'package:mpyc_raceday/features/rc_race/data/rc_race_repository_domain.dart';
import 'package:raceday_domain/data.dart' as d;

void main() {
  test('session statuses map both ways', () {
    for (final s in RaceSessionStatus.values) {
      expect(
        DomainRcRaceRepository.statusFrom(DomainRcRaceRepository.statusTo(s)),
        s,
      );
    }
  });

  test('event becomes a RaceSession with course names filled in', () {
    const course = d.Course(
      id: 'c1',
      clubId: 'club',
      courseNumber: '12',
      name: 'Windward-Leeward',
    );
    final e = d.RaceEvent(
      id: 'e1',
      clubId: 'club',
      name: 'Wednesday Night',
      eventDate: DateTime(2026, 6, 3),
      startTime: 18 * 60 + 25,
      sessionStatus: d.RaceSessionStatus.running,
      courseId: 'c1',
      raceStartId: 's1',
      fleetCourses: const {'PHRF A': d.FleetCourse(courseId: 'c1')},
    );
    final s = DomainRcRaceRepository.sessionFrom(e, {'c1': course});
    expect(s.status, RaceSessionStatus.running);
    expect(s.date, DateTime(2026, 6, 3, 18, 25));
    expect(s.courseName, 'Windward-Leeward');
    expect(s.courseNumber, '12');
    expect(s.raceStartId, 's1');
    expect(s.fleetCourses['PHRF A'], {
      'courseId': 'c1',
      'courseName': 'Windward-Leeward',
      'courseNumber': '12',
    });
  });
}
