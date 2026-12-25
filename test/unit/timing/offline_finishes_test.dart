import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/offline/offline_store.dart';
import 'package:mpyc_raceday/features/timing/application/finish_outbox.dart';
import 'package:mpyc_raceday/features/timing/application/finish_recorder.dart';
import 'package:mpyc_raceday/features/timing/data/models/timing_models.dart';
import 'package:mpyc_raceday/features/timing/presentation/timing_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/timing_fakes.dart';

class _FullStore extends MemoryOfflineStore {
  @override
  Future<void> write(String key, Object? value) async =>
      throw StateError('storage full');
}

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

  test(
    'storage failure is visible and the in-memory finish can still sync',
    () async {
      container.dispose();
      store = _FullStore();
      container = open();
      repo.failFinishSavesWith = StateError('no signal');
      await recorder().recordFinish(sailNumber: '606', finishedAt: at(20));
      expect(outbox().state.storageFailed, isTrue);
      expect(outbox().forStart('rs1').single.sailNumber, '606');
      repo.failFinishSavesWith = null;
      expect(await outbox().flush(), 1);
      expect(repo.finishes.single.finishTimestamp, at(20));
    },
  );

  test(
    'a save reaches storage before the network replies and is not resent in flight',
    () async {
      repo.holdFinishSave = Completer<void>();
      final first = recorder().recordFinish(
        sailNumber: '101',
        finishedAt: at(12),
      );
      final second = recorder().recordFinish(
        sailNumber: '202',
        finishedAt: at(13),
      );
      await pumpEventQueue();
      final rows = await store.read(FinishOutbox.storeKey) as List;
      final kept = rows.map(finishFromJson).whereType<FinishRecord>();
      expect(kept.map((f) => (f.sailNumber, f.position)), [
        ('101', 1),
        ('202', 2),
      ]);
      expect(await outbox().flush(), 0);
      repo.holdFinishSave!.complete();
      await Future.wait([first, second]);
      expect(repo.finishSaves, 2);
      expect(await store.read(FinishOutbox.storeKey), isEmpty);
    },
  );

  test('a save in flight survives leaving the scoring screen', () async {
    repo.holdFinishSave = Completer<void>();
    final provider = finishRecorderProvider('rs2');
    final sub = container.listen(provider, (_, _) {});
    final save = container
        .read(provider.notifier)
        .recordFinish(sailNumber: '303', finishedAt: at(42));
    await pumpEventQueue();
    sub.close();
    await pumpEventQueue();
    repo.failFinishSavesWith = StateError('offline');
    repo.holdFinishSave!.complete();
    final record = await save;
    expect(outbox().forStart('rs2').single.id, record.id);
  });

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

    expect(outbox().state.waiting, isEmpty);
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

    expect(outbox().state.waiting, isEmpty);
    expect(rejected.single.record.sailNumber, 'A');
    expect(recorder().contains('A'), isFalse);
    expect(recorder().nextPosition, 1);
    await sub.cancel();

    container.dispose();
    container = open();
    await outbox().ready();
    final rejectedFinish = outbox().state.rejectedFor('rs1').single;
    expect(rejectedFinish.finishTimestamp, at(1));
    expect(outbox().state.rejectedFor('rs2'), isEmpty);
    repo.failFinishSavesWith = null;
    expect(await outbox().flush(), 0);
    await outbox().add(rejectedFinish);
    expect(await outbox().flush(), 1);
    expect(repo.finishes.single.id, rejectedFinish.id);
    expect(outbox().state.rejected, isEmpty);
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
    expect(outbox().state.waiting, isEmpty);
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
