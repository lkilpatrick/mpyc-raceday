import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/offline/offline_store.dart';
import 'package:mpyc_raceday/features/timing/application/finish_outbox.dart';
import 'package:mpyc_raceday/features/timing/application/finish_recorder.dart';
import 'package:mpyc_raceday/features/timing/data/models/timing_models.dart';
import 'package:mpyc_raceday/features/timing/presentation/timing_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/timing_fakes.dart';

void main() {
  late FakeTimingRepository repo;
  late MemoryOfflineStore store;
  late ProviderContainer container;
  final start = DateTime.utc(2026, 6, 1, 18, 5);
  DateTime at(int s) => start.add(Duration(seconds: s));

  ProviderContainer open() {
    final c = ProviderContainer(
      overrides: [
        timingRepositoryProvider.overrideWithValue(repo),
        offlineStoreProvider.overrideWithValue(store),
      ],
    );
    c.listen(finishRecorderProvider('rs1'), (_, _) {});
    return c;
  }

  FinishRecorder recorder() =>
      container.read(finishRecorderProvider('rs1').notifier);
  FinishOutbox outbox() => container.read(finishOutboxProvider.notifier);

  setUp(() async {
    repo = FakeTimingRepository();
    store = MemoryOfflineStore();
    container = open();
    await pumpEventQueue();
  });

  tearDown(() => container.dispose());

  test('a finish taken with no signal is kept and shown', () async {
    repo.failFinishSavesWith = StateError('no signal');
    final f = await recorder().recordFinish(
      sailNumber: '101',
      finishedAt: at(1800),
      startTime: start,
    );
    await pumpEventQueue();

    expect(repo.finishes, isEmpty);
    expect(f.id, isNotEmpty);
    expect(outbox().contains(f.id), isTrue);
    expect(recorder().isWaiting(f), isTrue);
    expect(
      container.read(finishRecorderProvider('rs1')).single.sailNumber,
      '101',
    );
    expect(recorder().nextPosition, 2);
    expect(
      () => recorder().recordFinish(sailNumber: '101', finishedAt: at(1900)),
      throwsA(isA<DuplicateFinishException>()),
    );
  });

  test('waiting finishes are sent in order when signal returns', () async {
    repo.failFinishSavesWith = StateError('no signal');
    await recorder().recordFinish(
      sailNumber: 'A',
      finishedAt: at(10),
      startTime: start,
    );
    await recorder().recordFinish(
      sailNumber: 'B',
      finishedAt: at(20),
      startTime: start,
    );
    expect(await outbox().flush(), 0);

    repo.failFinishSavesWith = null;
    expect(await outbox().flush(), 2);
    await pumpEventQueue();

    expect(outbox().state, isEmpty);
    expect(
      [for (final f in repo.finishes) (f.sailNumber, f.position)],
      [('A', 1), ('B', 2)],
    );
    expect(repo.finishes.first.elapsedSeconds, 10);
    expect(container.read(finishRecorderProvider('rs1')), hasLength(2));
  });

  test('sending a finish twice keeps one row', () async {
    repo.failFinishSavesWith = StateError('no signal');
    final f = await recorder().recordFinish(sailNumber: 'A', finishedAt: at(5));
    repo.failFinishSavesWith = null;
    await repo.recordFinish(f); // the first try landed after all
    await outbox().flush();
    expect(repo.finishes, hasLength(1));
    expect(repo.finishes.single.id, f.id);
  });

  test('finishes survive the app being closed', () async {
    repo.failFinishSavesWith = StateError('no signal');
    await recorder().recordCode(
      sailNumber: 'X',
      code: LetterScore.dnf,
      at: at(30),
    );
    await recorder().recordFinish(
      sailNumber: 'A',
      finishedAt: at(40),
      startTime: start,
    );
    container.dispose();

    container = open();
    await outbox().ready();
    await pumpEventQueue();
    expect(outbox().forStart('rs1'), hasLength(2));
    expect(recorder().nextPosition, 2);

    repo.failFinishSavesWith = null;
    await outbox().flush();
    final bySail = {for (final f in repo.finishes) f.sailNumber: f};
    expect(bySail['X']!.letterScore, LetterScore.dnf);
    expect(bySail['A']!.position, 1);
    expect(bySail['A']!.finishTimestamp, at(40));
  });

  test('undo of a waiting finish drops it and moves later ones up', () async {
    repo.failFinishSavesWith = StateError('no signal');
    final a = await recorder().recordFinish(sailNumber: 'A', finishedAt: at(1));
    await recorder().recordFinish(sailNumber: 'B', finishedAt: at(2));
    await pumpEventQueue();

    await recorder().undo(a);
    repo.failFinishSavesWith = null;
    await outbox().flush();

    expect(
      [for (final f in repo.finishes) (f.sailNumber, f.position)],
      [('B', 1)],
    );
  });

  test('a finish the server refuses is reported, not retried', () async {
    repo.failFinishSavesWith = StateError('no signal');
    await recorder().recordFinish(sailNumber: 'A', finishedAt: at(1));
    final rejected = <FinishRejection>[];
    final sub = outbox().rejections.listen(rejected.add);

    repo.failFinishSavesWith = const PostgrestException(
      message: 'new row violates row-level security policy',
      code: '42501',
    );
    expect(await outbox().flush(), 0);
    await pumpEventQueue();

    expect(outbox().state, isEmpty);
    expect(rejected.single.record.sailNumber, 'A');
    await sub.cancel();
  });

  test('a refusal while saving straight away is shown at once', () async {
    repo.failFinishSavesWith = const PostgrestException(
      message: 'permission denied',
      code: '42501',
    );
    await expectLater(
      recorder().recordFinish(sailNumber: 'A', finishedAt: at(1)),
      throwsA(isA<PostgrestException>()),
    );
    expect(outbox().state, isEmpty);
    expect(recorder().contains('A'), isFalse);
  });

  test('only answers from the server count as refusals', () {
    expect(refusedByServer(StateError('x')), isFalse);
    expect(
      refusedByServer(const PostgrestException(message: 'm', code: '502')),
      isFalse,
    );
    expect(
      refusedByServer(const PostgrestException(message: 'm', code: '08006')),
      isFalse,
    );
    expect(
      refusedByServer(const PostgrestException(message: 'm', code: '42501')),
      isTrue,
    );
    expect(
      refusedByServer(const PostgrestException(message: 'm', code: 'PGRST301')),
      isTrue,
    );
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ).hasMatch(newRecordId()),
      isTrue,
    );
  });
}
