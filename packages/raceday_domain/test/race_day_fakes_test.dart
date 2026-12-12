import 'package:raceday_domain/raceday_domain.dart';
import 'package:raceday_domain/testing.dart';
import 'package:test/test.dart';

void main() {
  test('check-in upserts by event and sail number', () async {
    final repo = FakeCheckinRepository();
    final id1 = await repo.saveCheckin(
      const BoatCheckin(id: '', clubId: 'c', eventId: 'e', sailNumber: '42'),
    );
    final id2 = await repo.saveCheckin(
      const BoatCheckin(
        id: '',
        clubId: 'c',
        eventId: 'e',
        sailNumber: '42',
        crewCount: 3,
      ),
    );
    expect(id2, id1);
    final list = await repo.watchCheckins('e').first;
    expect(list.single.crewCount, 3);
  });

  test('finish records stream in position order and keep ScoreCode', () async {
    final repo = FakeFinishRecordRepository();
    await repo.saveAll(const [
      FinishRecord(
        id: '',
        clubId: 'c',
        eventId: 'e',
        sailNumber: 'B',
        position: 2,
      ),
      FinishRecord(
        id: '',
        clubId: 'c',
        eventId: 'e',
        sailNumber: 'A',
        position: 1,
      ),
      FinishRecord(
        id: '',
        clubId: 'c',
        eventId: 'e',
        sailNumber: 'C',
        code: ScoreCode.dnf,
      ),
    ]);
    final list = await repo.watchFinishes('e').first;
    expect(list.map((f) => f.sailNumber), ['A', 'B', 'C']);
    expect(list.last.code, ScoreCode.dnf);
  });

  test('wind group range wraps through north', () {
    const n = WindGroup(
      id: 'n',
      clubId: 'c',
      code: 'N',
      label: 'N',
      windFrom: 320,
      windTo: 20,
    );
    expect(n.contains(350), isTrue);
    expect(n.contains(10), isTrue);
    expect(n.contains(200), isFalse);
  });

  test('course sequence display', () {
    const course = Course(
      id: '23',
      clubId: 'c',
      courseNumber: '23',
      name: 'Course 23',
      finishType: FinishType.clubMark,
      legs: [
        CourseLeg(
          order: 1,
          markCode: '1',
          rounding: Rounding.port,
          isStart: true,
        ),
        CourseLeg(order: 2, markCode: 'X', rounding: Rounding.port),
        CourseLeg(order: 3, markCode: '1', rounding: Rounding.starboard),
        CourseLeg(
          order: 4,
          markCode: 'X',
          rounding: Rounding.starboard,
          isFinish: true,
        ),
      ],
    );
    expect(course.sequenceDisplay, 'START → Xp → 1s → FINISH(X)');
  });

  test('role helpers mirror RLS helpers', () {
    expect({AppRole.rcChair}.isRc, isTrue);
    expect({AppRole.skipper}.isRc, isFalse);
    expect({AppRole.skipper}.isRcOrSkipper, isTrue);
    expect({AppRole.webAdmin}.isBoard, isTrue);
    expect(AppRole.fromWire('rc_chair'), AppRole.rcChair);
  });
}
