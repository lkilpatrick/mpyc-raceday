import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpyc_raceday/shared/utils/sail_badge.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../../../core/clock.dart';
import '../../../../boat_checkin/data/models/boat_checkin.dart';
import '../../../../boat_checkin/presentation/boat_checkin_providers.dart';
import '../../../../timing/application/finish_outbox.dart';
import '../../../../timing/application/finish_recorder.dart';
import '../../../../timing/data/models/timing_models.dart';
import '../../../../timing/presentation/mobile/finish_sync_status.dart';
import '../../../../timing/presentation/timing_providers.dart';
import '../../../application/race_control.dart';
import '../../../application/score_sheet.dart';
import '../../../data/models/race_session.dart';
import '../../rc_race_providers.dart';

/// Step 5: Scoring — tap boats to record finish, DNF, abandon.
class RcScoringStep extends ConsumerStatefulWidget {
  const RcScoringStep({super.key, required this.session});

  final RaceSession session;

  @override
  ConsumerState<RcScoringStep> createState() => _RcScoringStepState();
}

class _RcScoringStepState extends ConsumerState<RcScoringStep> {
  final _crossings = <DateTime>[];
  final _scroll = ScrollController();
  Timer? _reviewTimer;
  bool _moving = false;
  DateTime? _lastUndoDeadline;
  Timer? _undoTimer;
  int _tapOrder = 0;
  String? _lastFinishId;
  bool _autoReviewTriggered = false;
  StreamSubscription<FinishRejection>? _rejections;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    _rejections = ref
        .read(finishOutboxProvider.notifier)
        .rejections
        .listen(_showRejected);
  }

  @override
  void dispose() {
    _reviewTimer?.cancel();
    _scroll.dispose();
    _undoTimer?.cancel();
    _rejections?.cancel();
    WakelockPlus.disable();
    super.dispose();
  }

  void _showRejected(FinishRejection r) {
    if (!mounted || r.record.raceStartId != _raceStartId) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$r'), backgroundColor: Colors.red));
  }

  @override
  Widget build(BuildContext context) {
    final raceStartId = widget.session.raceStartId ?? '';
    final finishesAsync = ref.watch(finishRecordsProvider(raceStartId));
    // Saved finishes plus any taken without signal, still on this phone.
    final allFinishes = ref.watch(finishRecorderProvider(raceStartId));
    final queue = ref.watch(finishOutboxProvider);
    final waiting = queue.waiting
        .where((r) => r.raceStartId == raceStartId)
        .map((r) => r.id)
        .toSet();
    final checkinsAsync = ref.watch(eventCheckinsProvider(widget.session.id));
    final sheet = ScoreSheet(checkinsAsync.value ?? [], allFinishes);
    final available = sheet.unscored;
    final ready = _readyForReview();
    if (ready && !_autoReviewTriggered) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _readyForReview()) _scheduleReview();
      });
    } else if (!ready) {
      _reviewTimer?.cancel();
      _autoReviewTriggered = false;
    }

    return Column(
      children: [
        // Race clock
        if (widget.session.startTime != null)
          _ScoringClock(startTime: widget.session.startTime!),

        // BIG FINISH button
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: SizedBox(
            width: double.infinity,
            height: 72,
            child: FilledButton(
              onPressed: raceStartId.isEmpty || _moving ? null : _onFinishTap,
              style: FilledButton.styleFrom(
                backgroundColor: Colors.green,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: const Text(
                'FINISH',
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 4,
                ),
              ),
            ),
          ),
        ),

        // Keep the clock and FINISH in reach while scrolling a large fleet.
        Expanded(
          child: CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    if (_crossings.isNotEmpty)
                      _PendingFinishCard(
                        position: nextPositionOf(allFinishes),
                        pendingTime: _crossings.first,
                        count: _crossings.length,
                        startTime: widget.session.startTime,
                        checkins: available,
                        onBoatSelected: _confirmFinishForBoat,
                        onCancel: () => setState(() => _crossings.removeAt(0)),
                      ),
                    FinishSyncStatus(raceStartId: raceStartId),
                    if (checkinsAsync.hasError || finishesAsync.hasError)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'Unable to refresh the fleet or scores. Check your connection and keep a paper backup.',
                        ),
                      )
                    else if (checkinsAsync.isLoading || finishesAsync.isLoading)
                      const LinearProgressIndicator()
                    else if (sheet.checkins.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Text(
                          '${sheet.checkins.length - available.length} of ${sheet.checkins.length} scored · ${available.length} remaining',
                        ),
                      ),
                    if (_crossings.isEmpty)
                      // Special score buttons
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        child: Row(
                          children: [
                            _SpecialBtn(
                              'DNF',
                              Colors.orange,
                              () => _recordSpecial(LetterScore.dnf),
                            ),
                            const SizedBox(width: 6),
                            _SpecialBtn(
                              'DNS',
                              Colors.grey,
                              () => _recordSpecial(LetterScore.dns),
                            ),
                            const SizedBox(width: 6),
                            _SpecialBtn(
                              'DSQ',
                              Colors.red,
                              () => _recordSpecial(LetterScore.dsq),
                            ),
                            const SizedBox(width: 6),
                            _SpecialBtn(
                              'OCS',
                              Colors.red.shade300,
                              () => _recordSpecial(LetterScore.ocs),
                            ),
                          ],
                        ),
                      ),

                    if (allFinishes.isEmpty &&
                        _crossings.isEmpty &&
                        finishesAsync.hasValue)
                      const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'No finishes recorded yet',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                  ],
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                sliver: SliverList.builder(
                  itemCount: allFinishes.length,
                  itemBuilder: (_, i) {
                    final f = allFinishes[i];
                    final elapsed = Duration(seconds: f.elapsedSeconds.toInt());
                    final isFinished = f.letterScore == LetterScore.finished;
                    final label = isFinished
                        ? '${elapsed.inMinutes}:${(elapsed.inSeconds % 60).toString().padLeft(2, '0')}'
                        : f.letterScore.name.toUpperCase();

                    // Can undo if it's the last finish and within 30 seconds
                    final canUndo =
                        _lastFinishId == f.id &&
                        _lastUndoDeadline != null &&
                        ref.read(clockProvider)().isBefore(_lastUndoDeadline!);

                    return Card(
                      color: isFinished ? null : Colors.orange.shade50,
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isFinished
                              ? Colors.green
                              : Colors.orange,
                          child: Text(
                            isFinished ? '${f.position}' : label[0],
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        title: Text(
                          '${f.sailNumber}${f.boatName.isNotEmpty ? ' — ${f.boatName}' : ''}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Text(
                          waiting.contains(f.id)
                              ? '$label · ${queue.storageFailed ? "copy to paper" : "saved on this phone"}'
                              : label,
                        ),
                        trailing: canUndo
                            ? IconButton(
                                icon: const Icon(
                                  Icons.undo,
                                  color: Colors.orange,
                                ),
                                onPressed: () => _undoFinish(f),
                              )
                            : null,
                      ),
                    );
                  },
                ),
              ),
              SliverToBoxAdapter(
                child:
                    // Bottom actions
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: SizedBox(
                                  height: 48,
                                  child: OutlinedButton.icon(
                                    onPressed: _confirmAbandon,
                                    icon: const Icon(
                                      Icons.cancel,
                                      color: Colors.red,
                                      size: 16,
                                    ),
                                    label: const Text(
                                      'Abandon',
                                      softWrap: false,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.red,
                                        fontSize: 13,
                                      ),
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      side: const BorderSide(color: Colors.red),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                flex: 2,
                                child: SizedBox(
                                  height: 48,
                                  child: FilledButton.icon(
                                    onPressed: _crossings.isEmpty && !_moving
                                        ? _moveToReview
                                        : null,
                                    icon: const Icon(
                                      Icons.rate_review,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Review Results',
                                      style: TextStyle(fontSize: 14),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            height: 40,
                            child: TextButton.icon(
                              onPressed: _crossings.isEmpty && !_moving
                                  ? _backToRunning
                                  : null,
                              icon: const Icon(Icons.arrow_back, size: 16),
                              label: const Text(
                                'Back to Racing',
                                style: TextStyle(fontSize: 12),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _onFinishTap() {
    HapticFeedback.heavyImpact();
    setState(() => _crossings.add(ref.read(clockProvider)()));
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  String get _raceStartId => widget.session.raceStartId ?? '';

  FinishRecorder get _recorder =>
      ref.read(finishRecorderProvider(_raceStartId).notifier);

  Future<void> _confirmFinishForBoat(BoatCheckin boat) async {
    if (_crossings.isEmpty) return;
    // Consume just this tap immediately. A second crossing can be timed
    // while the first write is still on the network.
    final finishedAt = _crossings.first;
    final order = ++_tapOrder;
    setState(() => _crossings.removeAt(0));
    if (_scroll.hasClients) _scroll.jumpTo(0);
    try {
      final saved = await _recorder.recordFinish(
        sailNumber: boat.sailNumber,
        boatName: boat.boatName,
        boatCheckinId: boat.id,
        finishedAt: finishedAt,
        startTime: widget.session.startTime,
      );
      if (!mounted || order != _tapOrder) return;
      _undoTimer?.cancel();
      _undoTimer = Timer(const Duration(seconds: 30), () {
        if (mounted) setState(() => _lastFinishId = null);
      });
      setState(() {
        _lastFinishId = saved.id;
        _lastUndoDeadline = ref
            .read(clockProvider)()
            .add(const Duration(seconds: 30));
      });
    } on DuplicateFinishException catch (e) {
      if (mounted) setState(() => _crossings.insert(0, finishedAt));
      _showDuplicate(e);
    } on RaceClosedException catch (e) {
      _showClosed(e);
    } catch (_) {
      _showSaveFailure(boat.sailNumber);
    }
  }

  void _showSaveFailure(String sail) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Could not save sail $sail. Check the result and use the paper sheet.',
        ),
        backgroundColor: Colors.red,
      ),
    );
  }

  void _showClosed(RaceClosedException e) {
    if (!mounted) return;
    setState(_crossings.clear);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$e'), backgroundColor: Colors.red));
  }

  void _showDuplicate(DuplicateFinishException e) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$e'), backgroundColor: Colors.orange),
    );
  }

  Future<void> _recordSpecial(LetterScore score) async {
    final checkinsAsync = ref.read(eventCheckinsProvider(widget.session.id));
    final checkins = ScoreSheet(
      checkinsAsync.value ?? [],
      ref.read(finishRecorderProvider(_raceStartId)),
    ).unscored;
    if (checkins.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No unscored boats are available.')),
      );
      return;
    }
    final selected = await showDialog<BoatCheckin>(
      context: context,
      builder: (dialogContext) => _BoatPickerDialog(
        title: score.name.toUpperCase(),
        checkins: checkins,
      ),
    );
    if (selected == null || !mounted) return;

    try {
      await _recorder.recordCode(
        sailNumber: selected.sailNumber,
        boatName: selected.boatName,
        boatCheckinId: selected.id,
        code: score,
        at: ref.read(clockProvider)(),
      );
    } on DuplicateFinishException catch (e) {
      _showDuplicate(e);
    } on RaceClosedException catch (e) {
      _showClosed(e);
    } catch (_) {
      _showSaveFailure(selected.sailNumber);
    }
  }

  Future<void> _undoFinish(FinishRecord record) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Undo Finish?'),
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
    if (confirm == true && mounted) {
      try {
        await _recorder.undo(record);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Could not undo the finish. Check the sheet before trying again.',
              ),
            ),
          );
        }
        return;
      }
      if (!mounted) return;
      setState(() {
        _lastFinishId = null;
        _lastUndoDeadline = null;
      });
    }
  }

  Future<void> _confirmAbandon() async {
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final controller = TextEditingController();
        return AlertDialog(
          title: const Text('Abandon Race?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'This will end scoring and mark the race as abandoned.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Reason (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, controller.text.trim()),
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('ABANDON'),
            ),
          ],
        );
      },
    );
    if (reason != null) {
      // Cancels the race for every mode: no finishes, demo fleet stopped,
      // race start marked abandoned and the fleet told (push included).
      await ref
          .read(raceControlProvider)
          .abandon(
            widget.session.id,
            reason: reason,
            raceStartId: widget.session.raceStartId,
          );
    }
  }

  bool _readyForReview() {
    final queue = ref.read(finishOutboxProvider);
    final checkins = ref
        .read(eventCheckinsProvider(widget.session.id))
        .asData
        ?.value;
    final finishes = ref
        .read(finishRecordsProvider(_raceStartId))
        .asData
        ?.value;
    return !_moving &&
        _crossings.isEmpty &&
        _raceStartId.isNotEmpty &&
        !queue.waiting.any((f) => f.raceStartId == _raceStartId) &&
        queue.rejectedFor(_raceStartId).isEmpty &&
        checkins != null &&
        finishes != null &&
        ScoreSheet(checkins, finishes).complete;
  }

  void _scheduleReview() {
    if (_autoReviewTriggered) return;
    _autoReviewTriggered = true;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('All boats scored — moving to review...'),
        duration: Duration(seconds: 2),
      ),
    );
    _reviewTimer = Timer(const Duration(seconds: 2), () {
      if (mounted &&
          ModalRoute.isCurrentOf(context) == true &&
          _readyForReview()) {
        _moveToReview();
      }
    });
  }

  Future<void> _backToRunning() async {
    _reviewTimer?.cancel();
    await ref
        .read(rcRaceRepositoryProvider)
        .updateStatus(widget.session.id, RaceSessionStatus.running);
  }

  Future<void> _moveToReview() async {
    if (_moving || _crossings.isNotEmpty) return;
    _reviewTimer?.cancel();
    setState(() => _moving = true);
    try {
      await ref.read(rcRaceRepositoryProvider).moveToReview(widget.session.id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not open review. Reconnect and try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _moving = false);
    }
  }
}

class _ScoringClock extends StatelessWidget {
  const _ScoringClock({required this.startTime});

  final DateTime startTime;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: Stream.periodic(const Duration(seconds: 1)),
      builder: (context, _) {
        final elapsed = DateTime.now().difference(startTime);
        final m = elapsed.inMinutes;
        final s = elapsed.inSeconds % 60;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 6),
          color: Colors.black,
          child: Text(
            '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.green,
              fontSize: 36,
              fontWeight: FontWeight.bold,
              fontFamily: 'monospace',
            ),
          ),
        );
      },
    );
  }
}

/// Card shown after tapping FINISH — lets RC pick which boat crossed.
class _PendingFinishCard extends StatelessWidget {
  const _PendingFinishCard({
    required this.position,
    required this.pendingTime,
    required this.startTime,
    required this.checkins,
    required this.count,
    required this.onBoatSelected,
    required this.onCancel,
  });

  final int position;
  final DateTime pendingTime;
  final DateTime? startTime;
  final List<BoatCheckin> checkins;
  final int count;
  final ValueChanged<BoatCheckin> onBoatSelected;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final elapsed = startTime != null
        ? pendingTime.difference(startTime!).inSeconds
        : 0;
    final m = elapsed ~/ 60;
    final s = elapsed % 60;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Position $position',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
              Text(
                '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.close, size: 20),
                tooltip: 'Discard this crossing',
                onPressed: onCancel,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            checkins.isEmpty
                ? 'No unscored boats available'
                : count > 1
                ? '$count times waiting · Select the first boat'
                : 'Select the boat that crossed',
            style: const TextStyle(fontSize: 13, color: Colors.black87),
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: checkins.map<Widget>((c) {
              return ActionChip(
                label: Text(
                  c.sailNumber,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                avatar: const Icon(Icons.sailing, size: 16),
                onPressed: () => onBoatSelected(c),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _SpecialBtn extends StatelessWidget {
  const _SpecialBtn(this.label, this.color, this.onTap);

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: SizedBox(
        height: 36,
        child: FilledButton(
          onPressed: onTap,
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
}

class _BoatPickerDialog extends StatelessWidget {
  const _BoatPickerDialog({required this.title, required this.checkins});

  final String title;
  final List<BoatCheckin> checkins;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: double.maxFinite,
        height: 300,
        child: ListView.builder(
          itemCount: checkins.length,
          itemBuilder: (_, i) {
            final c = checkins[i];
            return ListTile(
              leading: CircleAvatar(
                child: Text(
                  sailBadge(c.sailNumber),
                  style: const TextStyle(fontSize: 11),
                ),
              ),
              title: Text('${c.boatName} (${c.sailNumber})'),
              onTap: () => Navigator.pop(context, c),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
