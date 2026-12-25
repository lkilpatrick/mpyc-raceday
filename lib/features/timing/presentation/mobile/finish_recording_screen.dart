import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../boat_checkin/data/models/boat_checkin.dart';
import '../../../boat_checkin/presentation/boat_checkin_providers.dart';
import '../../application/finish_recorder.dart';
import '../../data/models/timing_models.dart';
import '../timing_providers.dart';
import 'finish_sync_status.dart';

class FinishRecordingScreen extends ConsumerStatefulWidget {
  const FinishRecordingScreen({super.key, required this.raceStartId});

  final String raceStartId;

  @override
  ConsumerState<FinishRecordingScreen> createState() =>
      _FinishRecordingScreenState();
}

class _FinishRecordingScreenState extends ConsumerState<FinishRecordingScreen> {
  DateTime? _startTime;
  final _sailController = TextEditingController();
  DateTime? _pendingFinishTime;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
  }

  @override
  void dispose() {
    _sailController.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final finishesAsync = ref.watch(finishRecordsProvider(widget.raceStartId));
    final finishes = ref.watch(finishRecorderProvider(widget.raceStartId));
    final start = ref.watch(raceStartByIdProvider(widget.raceStartId)).value;
    final closed = start?.isVoid ?? false;

    return Scaffold(
      backgroundColor: const Color(0xFF0D1B2A),
      body: SafeArea(
        child: Column(
          children: [
            // Back button
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.white),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            // Top: race clock
            _RaceClock(
              raceStartId: widget.raceStartId,
              onStartTimeResolved: (t) => _startTime = t,
            ),

            // BIG FINISH button
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: SizedBox(
                width: double.infinity,
                height: 80,
                child: FilledButton(
                  key: const Key('finish_button'),
                  onPressed: closed ? null : _onFinishTap,
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.green,
                    disabledBackgroundColor: Colors.red.shade900,
                    disabledForegroundColor: Colors.white70,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: Text(
                    closed
                        ? 'RACE ${RaceClosedException(start!).reason.toUpperCase()}'
                        : 'FINISH',
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 4,
                    ),
                  ),
                ),
              ),
            ),

            // Sail number entry (shown after FINISH tap)
            if (_pendingFinishTime != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 4,
                ),
                child: Card(
                  color: Colors.green.shade900,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      children: [
                        Text(
                          'Position ${nextPositionOf(ref.watch(finishRecorderProvider(widget.raceStartId)))} — Enter Sail #',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _sailController,
                                autofocus: true,
                                keyboardType: TextInputType.number,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                ),
                                decoration: const InputDecoration(
                                  hintText: 'Sail #',
                                  hintStyle: TextStyle(color: Colors.white54),
                                  border: OutlineInputBorder(),
                                  enabledBorder: OutlineInputBorder(
                                    borderSide: BorderSide(
                                      color: Colors.white54,
                                    ),
                                  ),
                                ),
                                onSubmitted: (_) => _confirmFinish(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              height: 56,
                              child: FilledButton(
                                onPressed: _confirmFinish,
                                child: const Icon(Icons.check, size: 28),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),

            // Per-boat quick finish buttons
            _BoatFinishGrid(
              raceStartId: widget.raceStartId,
              onFinishBoat: _finishBoat,
              onSpecialScore: _recordSpecial,
            ),

            // Special score buttons
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
              child: Row(
                children: [
                  _specialButton('DNF', Colors.orange, LetterScore.dnf),
                  const SizedBox(width: 6),
                  _specialButton('DNS', Colors.grey, LetterScore.dns),
                  const SizedBox(width: 6),
                  _specialButton('DSQ', Colors.red, LetterScore.dsq),
                  const SizedBox(width: 6),
                  _specialButton('OCS', Colors.red.shade300, LetterScore.ocs),
                  const SizedBox(width: 6),
                  _specialButton('RAF', Colors.purple, LetterScore.raf),
                  const SizedBox(width: 6),
                  _specialButton('RET', Colors.brown, LetterScore.ret),
                ],
              ),
            ),

            // Finish list
            Expanded(
              child: CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: FinishSyncStatus(raceStartId: widget.raceStartId),
                  ),
                  if (finishesAsync.isLoading)
                    const SliverToBoxAdapter(child: LinearProgressIndicator())
                  else if (finishesAsync.hasError)
                    const SliverToBoxAdapter(
                      child: Center(
                        child: Text(
                          'Could not refresh the finish sheet.',
                          style: TextStyle(color: Colors.white),
                        ),
                      ),
                    )
                  else if (finishes.isEmpty)
                    const SliverToBoxAdapter(
                      child: Center(
                        child: Text(
                          'No finishes recorded yet',
                          style: TextStyle(color: Colors.white54),
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverList.builder(
                      itemCount: finishes.length,
                      itemBuilder: (_, i) {
                        final f = finishes[i];
                        final elapsed = Duration(
                          seconds: f.elapsedSeconds.toInt(),
                        );
                        final label = f.letterScore == LetterScore.finished
                            ? '${elapsed.inMinutes}:${(elapsed.inSeconds % 60).toString().padLeft(2, '0')}'
                            : f.letterScore.name.toUpperCase();
                        return Card(
                          color: Colors.white.withValues(alpha: 0.1),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: Colors.white24,
                              child: Text(
                                '${f.position}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            title: Text(
                              f.sailNumber,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 18,
                              ),
                            ),
                            subtitle: Text(
                              label,
                              style: const TextStyle(color: Colors.white70),
                            ),
                            trailing: i == finishes.length - 1
                                ? IconButton(
                                    icon: const Icon(
                                      Icons.undo,
                                      color: Colors.orange,
                                    ),
                                    onPressed: () => _undoLast(f),
                                  )
                                : null,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _specialButton(String label, Color color, LetterScore score) {
    return Expanded(
      child: SizedBox(
        height: 40,
        child: FilledButton(
          onPressed: () => _recordSpecial(score),
          style: FilledButton.styleFrom(
            backgroundColor: color,
            padding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          child: Text(
            label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ),
      ),
    );
  }

  void _onFinishTap() {
    HapticFeedback.heavyImpact();
    setState(() {
      _pendingFinishTime = DateTime.now();
      _sailController.clear();
    });
  }

  Future<void> _confirmFinish() async {
    final sail = _sailController.text.trim();
    if (sail.isEmpty || _pendingFinishTime == null) return;

    final recorded = await _guardDuplicate(
      () => _recorder.recordFinish(
        sailNumber: sail,
        finishedAt: _pendingFinishTime!,
        startTime: _startTime,
      ),
    );
    if (!recorded || !mounted) return;

    setState(() {
      _pendingFinishTime = null;
      _sailController.clear();
    });
  }

  Future<void> _recordSpecial(LetterScore score) async {
    final sailController = TextEditingController();
    final sail = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(score.name.toUpperCase()),
        content: TextField(
          controller: sailController,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Sail Number'),
          keyboardType: TextInputType.number,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(dialogContext, sailController.text.trim()),
            child: const Text('Record'),
          ),
        ],
      ),
    );
    if (sail == null || sail.isEmpty) return;

    await _guardDuplicate(
      () => _recorder.recordCode(
        sailNumber: sail,
        code: score,
        at: DateTime.now(),
      ),
    );
  }

  Future<void> _finishBoat(BoatCheckin checkin) async {
    unawaited(HapticFeedback.heavyImpact());
    await _guardDuplicate(
      () => _recorder.recordFinish(
        sailNumber: checkin.sailNumber,
        boatName: checkin.boatName,
        boatCheckinId: checkin.id,
        finishedAt: DateTime.now(),
        startTime: _startTime,
      ),
    );
  }

  FinishRecorder get _recorder =>
      ref.read(finishRecorderProvider(widget.raceStartId).notifier);

  /// Runs [record]; shows a message instead if the boat is already recorded.
  Future<bool> _guardDuplicate(Future<Object?> Function() record) async {
    try {
      await record();
      return true;
    } on DuplicateFinishException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: Colors.orange),
        );
      }
      return false;
    } on RaceClosedException catch (e) {
      if (mounted) {
        setState(() => _pendingFinishTime = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: Colors.red),
        );
      }
      return false;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not save the result. Check the finish sheet before retrying.',
            ),
          ),
        );
      }
      return false;
    }
  }

  Future<void> _undoLast(FinishRecord record) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Undo Last Finish?'),
        content: Text(
          'Remove ${record.sailNumber} at position ${record.position}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Undo'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await _recorder.undo(record);
    }
  }
}

class _RaceClock extends ConsumerStatefulWidget {
  const _RaceClock({
    required this.raceStartId,
    required this.onStartTimeResolved,
  });

  final String raceStartId;
  final ValueChanged<DateTime> onStartTimeResolved;

  @override
  ConsumerState<_RaceClock> createState() => _RaceClockState();
}

class _RaceClockState extends ConsumerState<_RaceClock> {
  late final Stream<int> _ticker;
  DateTime? _startTime;

  @override
  void initState() {
    super.initState();
    _ticker = Stream.periodic(const Duration(seconds: 1), (i) => i);
  }

  @override
  Widget build(BuildContext context) {
    // Watch the specific race start by its document ID
    final startAsync = ref.watch(raceStartByIdProvider(widget.raceStartId));

    return StreamBuilder<int>(
      stream: _ticker,
      builder: (context, _) {
        // Resolve start time from the race start document
        if (_startTime == null) {
          startAsync.whenData((start) {
            if (start != null && start.startTime != null) {
              _startTime = start.startTime;
              widget.onStartTimeResolved(start.startTime!);
            }
          });
        }

        final elapsed = _startTime != null
            ? DateTime.now().difference(_startTime!).inSeconds
            : 0;
        final mins = elapsed ~/ 60;
        final secs = elapsed % 60;

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8),
          color: Colors.black,
          child: Text(
            '${mins.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.green,
              fontSize: 48,
              fontWeight: FontWeight.bold,
              fontFamily: 'monospace',
            ),
          ),
        );
      },
    );
  }
}

/// Grid of checked-in boats for quick finish recording.
/// Shows only boats that haven't finished yet.
class _BoatFinishGrid extends ConsumerWidget {
  const _BoatFinishGrid({
    required this.raceStartId,
    required this.onFinishBoat,
    required this.onSpecialScore,
  });

  final String raceStartId;
  final Future<void> Function(BoatCheckin) onFinishBoat;
  final Future<void> Function(LetterScore) onSpecialScore;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final startAsync = ref.watch(raceStartByIdProvider(raceStartId));
    return startAsync.when(
      loading: () => const SizedBox.shrink(),
      error: (e, s) => const SizedBox.shrink(),
      data: (start) {
        if (start == null) return const SizedBox.shrink();
        final eventId = start.eventId;
        final checkinsAsync = ref.watch(eventCheckinsProvider(eventId));

        return checkinsAsync.when(
          loading: () => const SizedBox.shrink(),
          error: (e, s) => const SizedBox.shrink(),
          data: (checkins) {
            final finishedSails = ref
                .watch(finishRecorderProvider(raceStartId))
                .map((f) => f.sailNumber)
                .toSet();
            final remaining = checkins
                .where((c) => !finishedSails.contains(c.sailNumber))
                .toList();

            if (remaining.isEmpty) return const SizedBox.shrink();

            return Container(
              constraints: const BoxConstraints(maxHeight: 140),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tap boat to finish (${remaining.length} remaining)',
                    style: const TextStyle(color: Colors.white54, fontSize: 11),
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: GridView.builder(
                      scrollDirection: Axis.horizontal,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: 6,
                            crossAxisSpacing: 6,
                            childAspectRatio: 0.5,
                          ),
                      itemCount: remaining.length,
                      itemBuilder: (_, i) {
                        final c = remaining[i];
                        return Material(
                          color: Colors.green.shade800,
                          borderRadius: BorderRadius.circular(8),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () => onFinishBoat(c),
                            onLongPress: () =>
                                _showSpecialMenu(context, c, ref),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    c.sailNumber,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  if (c.boatName.isNotEmpty)
                                    Text(
                                      c.boatName,
                                      style: const TextStyle(
                                        color: Colors.white70,
                                        fontSize: 9,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showSpecialMenu(
    BuildContext context,
    BoatCheckin checkin,
    WidgetRef ref,
  ) {
    showModalBottomSheet(
      context: context,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '${checkin.sailNumber} — ${checkin.boatName}',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.flag, color: Colors.orange),
              title: const Text('DNF — Did Not Finish'),
              onTap: () {
                Navigator.pop(sheetContext);
                _recordSpecialForBoat(ref, checkin, LetterScore.dnf);
              },
            ),
            ListTile(
              leading: const Icon(Icons.block, color: Colors.grey),
              title: const Text('DNS — Did Not Start'),
              onTap: () {
                Navigator.pop(sheetContext);
                _recordSpecialForBoat(ref, checkin, LetterScore.dns);
              },
            ),
            ListTile(
              leading: const Icon(Icons.cancel, color: Colors.red),
              title: const Text('DSQ — Disqualified'),
              onTap: () {
                Navigator.pop(sheetContext);
                _recordSpecialForBoat(ref, checkin, LetterScore.dsq);
              },
            ),
            ListTile(
              leading: Icon(Icons.warning, color: Colors.red.shade300),
              title: const Text('OCS — On Course Side'),
              onTap: () {
                Navigator.pop(sheetContext);
                _recordSpecialForBoat(ref, checkin, LetterScore.ocs);
              },
            ),
            ListTile(
              leading: const Icon(Icons.undo, color: Colors.brown),
              title: const Text('RET — Retired'),
              onTap: () {
                Navigator.pop(sheetContext);
                _recordSpecialForBoat(ref, checkin, LetterScore.ret);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Future<void> _recordSpecialForBoat(
    WidgetRef ref,
    BoatCheckin checkin,
    LetterScore score,
  ) async {
    try {
      await ref
          .read(finishRecorderProvider(raceStartId).notifier)
          .recordCode(
            sailNumber: checkin.sailNumber,
            boatName: checkin.boatName,
            boatCheckinId: checkin.id,
            code: score,
            at: DateTime.now(),
          );
    } on DuplicateFinishException {
      // Already recorded; the list shows it.
    }
  }
}
