import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/courses/data/courses_repository_domain.dart';
import 'package:mpyc_raceday/features/courses/data/models/course_config.dart';
import 'package:mpyc_raceday/features/courses/data/models/fleet_broadcast.dart';
import 'package:raceday_domain/data.dart' as d;

void main() {
  demoBroadcastTests();
  const marks = [
    d.Mark(id: 'u1', clubId: 'c', code: '1', name: 'Mark 1'),
    d.Mark(id: 'uX', clubId: 'c', code: 'X', name: 'X Buoy'),
  ];
  const winds = [
    d.WindGroup(
      id: 'w1',
      clubId: 'c',
      code: 'S_SW',
      label: 'S',
      windFrom: 200,
      windTo: 260,
    ),
  ];

  test('course codes translate to ids and back', () {
    const course = d.Course(
      id: 'k1',
      clubId: 'c',
      courseNumber: '7',
      name: 'Course 7',
      windGroupId: 'w1',
      finishType: d.FinishType.clubMark,
      finishMarkId: 'uX',
      legs: [
        d.CourseLeg(
          order: 1,
          markCode: '1',
          rounding: d.Rounding.port,
          isStart: true,
        ),
        d.CourseLeg(order: 2, markCode: 'X', rounding: d.Rounding.starboard),
        d.CourseLeg(
          order: 3,
          markCode: 'X',
          rounding: d.Rounding.starboard,
          isFinish: true,
        ),
      ],
    );
    final app = DomainCoursesRepository.courseFrom(course, marks, winds);
    expect(app.windDirectionBand, 'S_SW');
    expect(app.finishMarkId, 'X');
    expect(app.marks[1].markName, 'X');
    expect(app.marks[1].rounding, MarkRounding.starboard);
    expect(app.markSequenceDisplay, 'START → Xs → FINISH(X)');

    final back = DomainCoursesRepository.courseTo('c', app, marks, winds);
    expect(back.windGroupId, 'w1');
    expect(back.finishMarkId, 'uX');
    expect(back.legs.map((l) => l.markCode), ['1', 'X', 'X']);
    expect(back.legs.first.isStart, isTrue);
  });

  test('broadcast types use snake_case on the wire', () {
    for (final t in BroadcastType.values) {
      expect(
        DomainCoursesRepository.typeFrom(DomainCoursesRepository.typeTo(t)),
        t,
      );
    }
    expect(
      DomainCoursesRepository.typeTo(BroadcastType.vhfChannelChange),
      'vhf_channel_change',
    );
  });
}

class _Events extends Fake implements d.RaceEventRepository {
  _Events(this.event);
  final d.RaceEvent event;
  @override
  Stream<d.RaceEvent?> watchEvent(String eventId) => Stream.value(event);
}

class _Broadcasts extends Fake implements d.BroadcastRepository {
  final sent = <d.FleetBroadcast>[];
  @override
  Future<String> sendBroadcast(d.FleetBroadcast b) async {
    sent.add(b);
    return 'b1';
  }
}

class _Courses extends Fake implements d.CourseRepository {}

void demoBroadcastTests() {
  for (final demo in [true, false]) {
    test(
      'broadcast for a ${demo ? 'demo' : 'real'} event is_demo=$demo',
      () async {
        final b = _Broadcasts();
        final repo = DomainCoursesRepository(
          clubId: 'c',
          courses: _Courses(),
          events: _Events(
            d.RaceEvent(
              id: 'e1',
              clubId: 'c',
              name: 'Demo',
              eventDate: DateTime(2026, 12, 13),
              isDemo: demo,
            ),
          ),
          broadcasts: b,
        );
        await repo.sendBroadcast(
          FleetBroadcast(
            id: '',
            eventId: 'e1',
            sentBy: 'RC',
            message: 'Postponed',
            type: BroadcastType.values.first,
            sentAt: DateTime(2026, 12, 13),
            deliveryCount: 0,
          ),
        );
        expect(b.sent.single.isDemo, demo);
      },
    );
  }
}
