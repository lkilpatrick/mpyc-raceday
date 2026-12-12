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
}
