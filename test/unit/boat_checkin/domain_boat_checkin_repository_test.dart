import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/boat_checkin/data/boat_checkin_repository_domain.dart';
import 'package:mpyc_raceday/features/boat_checkin/data/models/boat.dart';
import 'package:mpyc_raceday/features/boat_checkin/data/models/boat_checkin.dart';
import 'package:raceday_domain/data.dart' as d;
import 'package:raceday_domain/testing.dart';

class _Unused implements d.BoatRepository, d.RaceEventRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  test('check-ins round-trip; the app label is not stored as a user', () async {
    final store = FakeCheckinRepository();
    final repo = DomainBoatCheckinRepository(
      clubId: 'club',
      checkins: store,
      boats: _Unused(),
      events: _Unused(),
    );
    await repo.checkInBoat(
      BoatCheckin(
        id: '',
        eventId: 'ev',
        boatId: '',
        sailNumber: '42',
        boatName: 'Answer',
        skipperName: 'Sam',
        boatClass: 'J/105',
        checkedInAt: DateTime.utc(2026, 6, 3, 18),
        checkedInBy: 'PRO',
        crewCount: 4,
        crewNames: const ['A', 'B'],
        safetyEquipmentVerified: true,
      ),
    );
    final stored = (await store.watchCheckins('ev').first).single;
    expect(stored.checkedInBy, isNull);
    expect(stored.crewCount, 4);
    final shown = (await repo.watchCheckins('ev').first).single;
    expect(shown.boatName, 'Answer');
    expect(shown.safetyEquipmentVerified, isTrue);
  });

  test('boat fleet names translate to fleet ids', () {
    const fleets = [
      d.Fleet(id: 'f1', clubId: 'club', code: 'PHRF_A', name: 'PHRF A'),
    ];
    final repo = DomainBoatCheckinRepository(
      clubId: 'club',
      checkins: FakeCheckinRepository(),
      boats: _Unused(),
      events: _Unused(),
    );
    const app = Boat(
      id: 'b1',
      sailNumber: '42',
      boatName: 'Answer',
      ownerName: 'Sam',
      boatClass: 'J/105',
      fleet: 'PHRF A',
    );
    final dom = repo.boatTo(app, fleets);
    expect(dom.fleetId, 'f1');
    expect(DomainBoatCheckinRepository.boatFrom(dom, fleets).fleet, 'PHRF A');
  });

  test('CSV lines honour quotes', () {
    expect(
      DomainBoatCheckinRepository.parseCsvLine(
        '42,"Answer, The",Sam,"J/105",99',
      ),
      ['42', 'Answer, The', 'Sam', 'J/105', '99'],
    );
  });
}
