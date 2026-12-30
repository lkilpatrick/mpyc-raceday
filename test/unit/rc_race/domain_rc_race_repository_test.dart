import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/rc_race/data/models/race_session.dart';
import 'package:mpyc_raceday/features/rc_race/data/rc_race_repository_domain.dart';
import 'package:raceday_domain/data.dart' as d;

void main() {
  test('scheduled 1 pm stays at 1 pm on both Pacific DST changeovers', () {
    for (final day in [DateTime(2027, 3, 14), DateTime(2027, 11, 7)]) {
      final event = d.RaceEvent(
        id: 'event',
        clubId: 'club',
        name: 'Series',
        eventDate: day,
        startTime: 13 * 60,
      );
      final session = DomainRcRaceRepository.sessionFrom(event, {});
      expect(session.date, DateTime(day.year, day.month, day.day, 13));
    }
  });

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

  test('start sequence publishes a start_method the database accepts', () async {
    // race_events.start_method is checked: only 'horn' or 'manual'.
    final events = _Events();
    final repo = DomainRcRaceRepository(
      clubId: 'club',
      events: events,
      courses: _Unused(),
      broadcasts: _Unused(),
    );
    await repo.markStarted(
      'e1',
      raceStartId: 'rs1',
      startTime: DateTime(2026, 6, 3, 18, 30),
    );
    expect(events.startMethod, anyOf('horn', 'manual'));
    expect(events.raceStartId, 'rs1');
    await repo.markStarted(
      'e1',
      raceStartId: 'rs2',
      startTime: DateTime(2026),
      method: 'horn',
    );
    expect(events.startMethod, 'horn');
    expect(events.raceStartId, 'rs2');
  });

  test('clearing a start goes to the event repository', () async {
    final events = _Events();
    final repo = DomainRcRaceRepository(
      clubId: 'club',
      events: events,
      courses: _Unused(),
      broadcasts: _Unused(),
    );
    await repo.clearStart('e1');
    expect(events.cleared, ['e1']);
  });
}

class _Events extends Fake implements d.RaceEventRepository {
  String? startMethod;
  String? raceStartId;
  d.RaceSessionStatus? status;
  final cleared = <String>[];

  @override
  Future<void> recordStart(
    String eventId, {
    required String raceStartId,
    required DateTime startedAt,
    required String method,
  }) async {
    this.raceStartId = raceStartId;
    startMethod = method;
  }

  @override
  Future<void> clearStart(String eventId) async => cleared.add(eventId);

  @override
  Future<void> updateSession(
    String eventId, {
    d.RaceSessionStatus? status,
    String? courseId,
    Map<String, d.FleetCourse>? fleetCourses,
    DateTime? startedAt,
    String? startMethod,
    bool? checkinsClosed,
    String? abandonedReason,
    bool? clubspotReady,
    String? vhfChannel,
  }) async {
    this.status = status;
    this.startMethod = startMethod;
  }
}

class _Unused extends Fake implements d.CourseRepository, d.BroadcastRepository {}
