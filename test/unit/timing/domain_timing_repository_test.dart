import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/timing/data/models/timing_models.dart';
import 'package:mpyc_raceday/features/timing/data/timing_repository_supabase.dart';
import 'package:raceday_domain/data.dart' as d;
import 'package:raceday_domain/raceday_domain.dart' show ScoreCode;
import 'package:raceday_domain/testing.dart';

class _NoBoats implements d.BoatRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  test(
    'timing screens round-trip starts and finishes through the domain',
    () async {
      final starts = FakeRaceStartRepository();
      final finishes = FakeFinishRecordRepository();
      final repo = DomainTimingRepository(
        clubId: 'club',
        starts: starts,
        finishes: finishes,
        boats: _NoBoats(),
      );

      final start = await repo.createRaceStart(
        const RaceStart(
          id: '',
          eventId: 'ev',
          raceNumber: 1,
          className: 'PHRF A',
        ),
      );
      expect(start.id, isNotEmpty);
      expect(
        (await repo.watchRaceStarts('ev').first).single.className,
        'PHRF A',
      );

      await repo.recordFinish(
        FinishRecord(
          id: '',
          raceStartId: start.id,
          sailNumber: '42',
          finishTimestamp: DateTime.utc(2026, 6, 3, 19),
          elapsedSeconds: 3600,
          letterScore: LetterScore.ocs,
          position: 1,
        ),
      );
      final stored = await finishes.watchFinishes('ev').first;
      expect(stored.single.code, ScoreCode.ocs);
      expect(stored.single.eventId, 'ev');

      final shown = await repo.watchFinishRecords(start.id).first;
      expect(shown.single.letterScore, LetterScore.ocs);
      expect(shown.single.elapsedSeconds, 3600);
    },
  );

  test('every letter score survives the round trip', () {
    for (final l in LetterScore.values) {
      expect(
        DomainTimingRepository.letterFrom(DomainTimingRepository.codeFrom(l)),
        l,
      );
    }
  });
}
