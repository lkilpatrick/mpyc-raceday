import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/timing/application/finish_recorder.dart';
import 'package:mpyc_raceday/features/timing/data/models/timing_models.dart';
import 'package:mpyc_raceday/features/timing/presentation/timing_providers.dart';

import '../../helpers/timing_fakes.dart';

void main() {
  late FakeTimingRepository repo;
  late ProviderContainer container;
  final start = DateTime.utc(2026, 6, 1, 18, 5);
  DateTime at(int s) => start.add(Duration(seconds: s));

  FinishRecorder recorder() =>
      container.read(finishRecorderProvider('rs1').notifier);

  setUp(() async {
    repo = FakeTimingRepository();
    container = ProviderContainer(
      overrides: [timingRepositoryProvider.overrideWithValue(repo)],
    );
    container.listen(finishRecorderProvider('rs1'), (_, _) {});
    await pumpEventQueue();
  });

  tearDown(() => container.dispose());

  test('positions and elapsed come from the start, not a counter', () async {
    await recorder().recordFinish(
      sailNumber: '101',
      finishedAt: at(1800),
      startTime: start,
    );
    await recorder().recordCode(
      sailNumber: '202',
      code: LetterScore.dnf,
      at: at(1900),
    );
    await recorder().recordFinish(
      sailNumber: '303',
      finishedAt: at(1850),
      startTime: start,
    );
    await pumpEventQueue();

    final bySail = {for (final f in repo.finishes) f.sailNumber: f};
    expect(bySail['101']!.position, 1);
    expect(bySail['101']!.elapsedSeconds, 1800);
    expect(bySail['202']!.position, 0);
    expect(bySail['303']!.position, 2);
    expect(recorder().nextPosition, 3);
  });

  test('a reopened screen continues numbering from saved finishes', () async {
    await repo.recordFinish(
      FinishRecord(
        id: '',
        raceStartId: 'rs1',
        sailNumber: 'OLD',
        finishTimestamp: at(100),
        elapsedSeconds: 100,
        position: 1,
      ),
    );
    await pumpEventQueue();
    expect(recorder().nextPosition, 2);
  });

  test('rejects the same boat twice', () async {
    await recorder().recordFinish(sailNumber: '101', finishedAt: at(10));
    expect(
      () => recorder().recordFinish(sailNumber: '101', finishedAt: at(20)),
      throwsA(isA<DuplicateFinishException>()),
    );
  });

  test('undo moves later finishers up one place', () async {
    final a = await recorder().recordFinish(
      sailNumber: 'A',
      finishedAt: at(10),
    );
    await recorder().recordFinish(sailNumber: 'B', finishedAt: at(20));
    await recorder().recordFinish(sailNumber: 'C', finishedAt: at(30));
    await pumpEventQueue();

    await recorder().undo(a);
    await pumpEventQueue();

    final bySail = {for (final f in repo.finishes) f.sailNumber: f.position};
    expect(bySail, {'B': 1, 'C': 2});
    expect(recorder().nextPosition, 3);
  });

  group('closed starts take no finishes', () {
    RaceStart startWith({
      bool recall = false,
      bool postponed = false,
      bool abandoned = false,
    }) => RaceStart(
      id: 'rs1',
      eventId: 'evt-1',
      raceNumber: 1,
      className: 'Fleet',
      startTime: start,
      isGeneralRecall: recall,
      isPostponed: postponed,
      isAbandoned: abandoned,
    );

    for (final (label, closed) in [
      ('abandoned', startWith(abandoned: true)),
      ('postponed', startWith(postponed: true)),
      ('recalled', startWith(recall: true)),
    ]) {
      test('a $label start refuses finishes and letter scores', () async {
        await repo.updateRaceStart(closed);
        await pumpEventQueue();
        expect(recorder().isClosed, isTrue);
        expect(
          () => recorder().recordFinish(sailNumber: '1', finishedAt: at(60)),
          throwsA(
            isA<RaceClosedException>().having(
              (e) => e.toString(),
              'message',
              contains(label),
            ),
          ),
        );
        expect(
          () => recorder().recordCode(
            sailNumber: '2',
            code: LetterScore.dnf,
            at: at(60),
          ),
          throwsA(isA<RaceClosedException>()),
        );
        expect(repo.finishes, isEmpty);
        expect(container.read(finishRecorderProvider('rs1')), isEmpty);
      });
    }

    test('abandoned mid-finishing: earlier finishes stay, no new ones', () async {
      await repo.updateRaceStart(startWith());
      await pumpEventQueue();
      await recorder().recordFinish(
        sailNumber: '101',
        finishedAt: at(900),
        startTime: start,
      );
      await repo.updateRaceStart(startWith(abandoned: true));
      await pumpEventQueue();
      expect(
        () => recorder().recordFinish(sailNumber: '202', finishedAt: at(950)),
        throwsA(isA<RaceClosedException>()),
      );
      expect(repo.finishes.map((f) => f.sailNumber), ['101']);
    });

    test('undoing the abandon reopens finishes', () async {
      await repo.updateRaceStart(startWith(abandoned: true));
      await pumpEventQueue();
      await repo.updateRaceStart(startWith());
      await pumpEventQueue();
      await recorder().recordFinish(sailNumber: '101', finishedAt: at(900));
      expect(repo.finishes, hasLength(1));
    });
  });
}
