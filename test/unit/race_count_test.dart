import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/timing/data/models/timing_models.dart';
import 'package:mpyc_raceday/features/timing/presentation/mobile/timing_dashboard_screen.dart';

RaceStart _start(String id, int race, {bool postponed = false, bool recall = false}) =>
    RaceStart(
      id: id,
      eventId: 'e',
      raceNumber: race,
      className: 'PHRF',
      isPostponed: postponed,
      isGeneralRecall: recall,
    );

void main() {
  test('postponed and recalled restarts do not add races', () {
    expect(
      raceCountFor([
        _start('a', 1, postponed: true),
        _start('b', 1, recall: true),
        _start('c', 1),
      ]),
      1,
    );
  });

  test('counts each race number once', () {
    expect(raceCountFor([_start('a', 1), _start('b', 2), _start('c', 2)]), 2);
    expect(raceCountFor(const []), 0);
  });

  test('never reports fewer races than the current race number', () {
    expect(raceCountFor([_start('a', 3)]), 3);
  });
}
