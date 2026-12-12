import 'package:raceday_domain/raceday_domain.dart';
import 'package:test/test.dart';

void main() {
  group('PHRF formulas', () {
    test('time-on-time 650/550', () {
      expect(phrfTimeOnTime(3600, 100), closeTo(3600, 1e-9));
      expect(phrfTimeOnTime(3600, 150), closeTo(3600 * 650 / 700, 1e-9));
    });
    test('time-on-time accepts negative ratings', () {
      expect(phrfTimeOnTime(3600, -30), closeTo(3600 * 650 / 520, 1e-9));
    });
    test('time-on-time rejects impossible ratings', () {
      expect(() => phrfTimeOnTime(3600, -550), throwsArgumentError);
    });
    test('time-on-distance', () {
      expect(phrfTimeOnDistance(3600, 150, 3), 3150);
      expect(phrfTimeOnDistance(3600, -30, 3), 3690);
    });
  });

  group('scoreRace', () {
    test('ranks by elapsed time with no handicap', () {
      final r = scoreRace(const [
        RaceEntry(sailNumber: 'B', elapsedSeconds: 1200),
        RaceEntry(sailNumber: 'A', elapsedSeconds: 1100),
        RaceEntry(sailNumber: 'C', elapsedSeconds: 1300),
      ]);
      expect(r.map((e) => e.sailNumber), ['A', 'B', 'C']);
      expect(r.map((e) => e.points), [1, 2, 3]);
      expect(r.map((e) => e.place), [1, 2, 3]);
    });

    test('time-on-time can reverse elapsed order', () {
      final r = scoreRace(const [
        RaceEntry(sailNumber: 'FAST', elapsedSeconds: 3000, rating: 0),
        RaceEntry(sailNumber: 'SLOW', elapsedSeconds: 3300, rating: 200),
      ], system: HandicapSystem.phrfTimeOnTime);
      expect(r.first.sailNumber, 'SLOW');
    });

    test('unrated boats are scored on elapsed time', () {
      final r = scoreRace(
        const [RaceEntry(sailNumber: 'X', elapsedSeconds: 1000)],
        system: HandicapSystem.phrfTimeOnDistance,
        distanceNm: 3,
      );
      expect(r.single.correctedSeconds, 1000);
    });

    test('time-on-distance requires a distance', () {
      expect(
        () => scoreRace(const [], system: HandicapSystem.phrfTimeOnDistance),
        throwsArgumentError,
      );
    });

    test('ties share the average of the places (A7)', () {
      final r = scoreRace(const [
        RaceEntry(sailNumber: 'A', elapsedSeconds: 1000),
        RaceEntry(sailNumber: 'B', elapsedSeconds: 1100.2),
        RaceEntry(sailNumber: 'C', elapsedSeconds: 1099.9),
        RaceEntry(sailNumber: 'D', elapsedSeconds: 1200),
      ]);
      final bySail = {for (final e in r) e.sailNumber: e};
      expect(bySail['A']!.points, 1);
      expect(bySail['B']!.points, 2.5);
      expect(bySail['C']!.points, 2.5);
      expect(bySail['B']!.place, 2);
      expect(bySail['D']!.points, 4);
    });

    test('letter scores: DNC on entries, others on starting area (A5)', () {
      final r = scoreRace(const [
        RaceEntry(sailNumber: 'A', elapsedSeconds: 1000),
        RaceEntry(sailNumber: 'B', code: ScoreCode.dnf),
        RaceEntry(sailNumber: 'C', code: ScoreCode.ocs),
        RaceEntry(sailNumber: 'D', code: ScoreCode.dnc),
      ]);
      final bySail = {for (final e in r) e.sailNumber: e};
      expect(bySail['A']!.points, 1);
      expect(bySail['B']!.points, 4); // 3 came to the starting area + 1
      expect(bySail['C']!.points, 4);
      expect(bySail['D']!.points, 5); // 4 entries + 1
      expect(bySail['B']!.place, isNull);
      expect(r.first.sailNumber, 'A');
    });
  });

  group('FinishSheet', () {
    final start = DateTime.utc(2026, 6, 1, 18, 5);
    DateTime at(int s) => start.add(Duration(seconds: s));

    test('records finishes in order and computes elapsed', () {
      final sheet = FinishSheet(
        startTime: start,
      ).recordFinish('101', at(1800)).recordFinish('202', at(1750));
      expect(sheet.positionOf('202'), 1);
      expect(sheet.positionOf('101'), 2);
      expect(sheet.nextPosition, 3);
      expect(sheet.elapsedSeconds(at(1800)), 1800);
    });

    test('rejects a boat recorded twice', () {
      final sheet = FinishSheet(startTime: start).recordFinish('101', at(10));
      expect(() => sheet.recordFinish('101', at(20)), throwsStateError);
      expect(
        () => sheet.recordCode('101', ScoreCode.dnf, at(20)),
        throwsStateError,
      );
    });

    test('undo moves later finishers up', () {
      final sheet = FinishSheet(
        startTime: start,
      ).recordFinish('A', at(10)).recordFinish('B', at(20)).remove('A');
      expect(sheet.positionOf('B'), 1);
      expect(sheet.contains('A'), isFalse);
    });

    test('elapsed is never negative', () {
      expect(FinishSheet(startTime: start).elapsedSeconds(at(-5)), 0);
    });

    test('toEntries feeds scoring, adding DNC for missing entrants', () {
      final sheet = FinishSheet(
        startTime: start,
      ).recordFinish('A', at(1000)).recordCode('B', ScoreCode.dnf, at(2000));
      final entries = sheet.toEntries(
        ratings: {'A': 120},
        entrants: ['A', 'B', 'C'],
      );
      expect(entries.map((e) => (e.sailNumber, e.code)), [
        ('A', ScoreCode.finished),
        ('B', ScoreCode.dnf),
        ('C', ScoreCode.dnc),
      ]);
      expect(entries.first.rating, 120);
      final scored = scoreRace(entries);
      expect(
        {for (final s in scored) s.sailNumber: s.points},
        {'A': 1, 'B': 3, 'C': 4},
      );
    });
  });
}
