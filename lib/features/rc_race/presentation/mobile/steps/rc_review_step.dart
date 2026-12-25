import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../../core/clock.dart';
import '../../../../../core/offline/offline_store.dart';
import '../../../../boat_checkin/presentation/boat_checkin_providers.dart';
import '../../../../courses/data/models/course_config.dart' show courseLabel;
import '../../../../timing/application/finish_outbox.dart';
import '../../../../timing/data/models/timing_models.dart';
import '../../../../timing/presentation/mobile/finish_sync_status.dart';
import '../../../../timing/presentation/timing_providers.dart';
import '../../../application/race_control.dart';
import '../../../application/score_sheet.dart';
import '../../../data/models/race_session.dart';
import '../../cancel_and_reset.dart';
import '../../rc_race_providers.dart';

/// Step 6: Review results, finalize, and mark ready for Clubspot export.
class RcReviewStep extends ConsumerStatefulWidget {
  const RcReviewStep({super.key, required this.session});

  final RaceSession session;

  @override
  ConsumerState<RcReviewStep> createState() => _RcReviewStepState();
}

class _RcReviewStepState extends ConsumerState<RcReviewStep> {
  final _notesController = TextEditingController();
  bool _finalizing = false;
  String? _warning;

  @override
  void initState() {
    super.initState();
    _notesController.text = widget.session.notes ?? '';
  }

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final raceStartId = session.raceStartId ?? '';
    final finishesAsync = ref.watch(finishRecordsProvider(raceStartId));
    final checkins = ref.watch(eventCheckinsProvider(session.id));
    final queue = ref.watch(finishOutboxProvider);
    final waiting = queue.waiting.where((f) => f.raceStartId == raceStartId);
    final waitingIds = {for (final f in waiting) f.id};
    final saved = finishesAsync.value ?? const <FinishRecord>[];
    final results = [
      ...saved,
      for (final f in waiting)
        if (!saved.any((r) => r.id == f.id || r.sailNumber == f.sailNumber)) f,
    ];
    final isFinalized = session.status == RaceSessionStatus.finalized;
    final isAbandoned = session.status == RaceSessionStatus.abandoned;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Status card
        if (isFinalized)
          _StatusCard(
            icon: Icons.check_circle,
            color: Colors.green,
            title: 'Results Finalized',
            subtitle: session.finalizedAt != null
                ? 'Finalized ${DateFormat.yMMMd().add_jm().format(session.finalizedAt!)}'
                : 'Results are locked and ready for export.',
          ),
        if (isAbandoned)
          _StatusCard(
            icon: Icons.cancel,
            color: Colors.red,
            title: 'Race Abandoned',
            subtitle: session.abandonedReason?.isNotEmpty == true
                ? 'Reason: ${session.abandonedReason}'
                : 'Race was abandoned.',
          ),
        if (session.clubspotReady)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.indigo.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.indigo.shade200),
            ),
            child: const Row(
              children: [
                Icon(Icons.cloud_upload, color: Colors.indigo),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Ready for Clubspot Export',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.indigo,
                    ),
                  ),
                ),
              ],
            ),
          ),

        // Race summary
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Race Summary',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const Divider(),
                _SummaryRow('Event', session.name),
                _SummaryRow('Date', DateFormat.yMMMd().format(session.date)),
                _SummaryRow(
                  'Course',
                  courseLabel(session.courseNumber, session.courseName),
                ),
                _SummaryRow(
                  'Boats Checked In',
                  checkins.hasError
                      ? 'Unavailable'
                      : checkins.hasValue
                      ? '${checkins.value!.length}'
                      : 'Loading…',
                ),
                if (checkins.hasValue && finishesAsync.hasValue)
                  _SummaryRow(
                    'Unscored',
                    '${ScoreSheet(checkins.value!, results).unscored.length}',
                  ),
                if (session.startTime != null)
                  _SummaryRow(
                    'Start Time',
                    DateFormat.Hms().format(session.startTime!),
                  ),
                _SummaryRow(
                  'Start Method',
                  session.startMethod == 'horn'
                      ? 'Horn Detected'
                      : session.startMethod == 'manual'
                      ? 'Manual Override'
                      : '—',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        FinishSyncStatus(raceStartId: raceStartId),

        // Results table
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Results',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                const Divider(),
                if (finishesAsync.hasError || checkins.hasError)
                  const Text(
                    'Unable to refresh results or check-ins. Reconnect before finalizing.',
                  )
                else if (finishesAsync.isLoading || checkins.isLoading)
                  const LinearProgressIndicator(),
                if (results.isNotEmpty || finishesAsync.asData != null)
                  _ResultsTable(results, waitingIds),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Notes
        if (!isFinalized)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Notes',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _notesController,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      hintText: 'Optional race notes...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),

        const SizedBox(height: 16),

        // Action buttons
        if (!isFinalized && !isAbandoned) ...[
          // Back to scoring
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton.icon(
              onPressed: _finalizing ? null : _backToScoring,
              icon: const Icon(Icons.arrow_back),
              label: const Text('Back to Scoring'),
            ),
          ),
          const SizedBox(height: 8),
          if (_warning != null || raceStartId.isEmpty)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _warning ?? 'A race start is required before finalizing.',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            ),
          // Finalize
          SizedBox(
            width: double.infinity,
            height: 56,
            child: FilledButton.icon(
              onPressed: _finalizing || raceStartId.isEmpty
                  ? null
                  : _finalizeResults,
              icon: Icon(_finalizing ? Icons.hourglass_top : Icons.lock),
              label: Text(
                _finalizing ? 'Checking results…' : 'Finalize Results',
                style: const TextStyle(fontSize: 16),
              ),
              style: FilledButton.styleFrom(backgroundColor: Colors.indigo),
            ),
          ),
        ],

        if (isAbandoned) ...[
          SizedBox(
            width: double.infinity,
            height: 56,
            child: FilledButton.icon(
              onPressed: _undoAbandon,
              icon: const Icon(Icons.undo),
              label: const Text(
                'Undo Abandon — Resume Race',
                style: TextStyle(fontSize: 16),
              ),
              style: FilledButton.styleFrom(backgroundColor: Colors.orange),
            ),
          ),
          // A demo race has its own Reset Demo Race button below.
          if (!session.isDemo) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton.icon(
                onPressed: _resetRaceToSetup,
                icon: const Icon(Icons.restart_alt, color: Colors.grey),
                label: const Text(
                  'Cancel & Reset Race',
                  style: TextStyle(color: Colors.grey),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: Colors.grey.shade400),
                ),
              ),
            ),
          ],
          const SizedBox(height: 8),
        ],

        if (isFinalized || isAbandoned) ...[
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.home),
              label: const Text('Return to RC Home'),
            ),
          ),
          if (session.isDemo) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton.icon(
                onPressed: _resetDemo,
                icon: const Icon(Icons.refresh),
                label: const Text('Reset Demo Race'),
                style: FilledButton.styleFrom(backgroundColor: Colors.orange),
              ),
            ),
          ],
        ],

        const SizedBox(height: 24),
      ],
    );
  }

  Future<void> _resetDemo() => _cancelAndReset();

  /// Cancel & reset: abandons a race still in progress, then wipes the run
  /// and returns it to Setup (demo races get fresh sample boats).
  Future<void> _cancelAndReset() async {
    await confirmCancelAndReset(context, ref, widget.session);
  }

  Future<void> _undoAbandon() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Resume Race?'),
        content: Text(
          RaceControl.resumeStatusFor(widget.session) ==
                  RaceSessionStatus.startPending
              ? 'This will undo the abandon and return the race to the start, '
                    'ready for a new start sequence.'
              : 'This will undo the abandon and return the race to scoring.\n\n'
                    'All existing finish records are preserved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.orange),
            child: const Text('RESUME'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    await ref.read(raceControlProvider).undoAbandon(widget.session);
  }

  Future<void> _resetRaceToSetup() => _cancelAndReset();

  Future<void> _backToScoring() async {
    await ref
        .read(rcRaceRepositoryProvider)
        .updateStatus(widget.session.id, RaceSessionStatus.scoring);
  }

  void _warn(String message) {
    if (mounted) setState(() => _warning = message);
  }

  /// Get a new snapshot after any upload, and again when the committee
  /// confirms. A stream's cached value may predate a successful write.
  Future<ScoreSheet?> _freshSheet(String eventId, String startId) async {
    final (session, checkins, finishes) = await (
      ref.read(rcRaceRepositoryProvider).watchSession(eventId).first,
      ref.refresh(eventCheckinsProvider(eventId).future),
      ref.refresh(finishRecordsProvider(startId).future),
    ).wait.timeout(offlineSendTimeout);
    if (!mounted) return null;
    if (session?.status != RaceSessionStatus.review ||
        session?.raceStartId != startId ||
        widget.session.id != eventId ||
        widget.session.raceStartId != startId) {
      _warn('The race changed. Reopen it before finalizing.');
      return null;
    }
    if (!_canLock(startId)) return null;
    return ScoreSheet(checkins, finishes);
  }

  bool _canLock(String startId) {
    final queue = ref.read(finishOutboxProvider);
    if (queue.rejectedFor(startId).isNotEmpty) {
      _warn('Review the refused results before finalizing.');
      return false;
    }
    if (queue.waiting.any((r) => r.raceStartId == startId)) {
      _warn(
        'Finishes are still on this phone. Reconnect and let them sync before finalizing.',
      );
      return false;
    }
    return true;
  }

  Future<void> _finalizeResults() async {
    final raceStartId = widget.session.raceStartId ?? '';
    final eventId = widget.session.id;
    if (_finalizing || raceStartId.isEmpty) return;
    setState(() {
      _warning = null;
      _finalizing = true;
    });
    try {
      final outbox = ref.read(finishOutboxProvider.notifier);
      await outbox.ready();
      if (!mounted) return;
      final pending = outbox.forStart(raceStartId);
      if (pending.isNotEmpty) await outbox.flush();
      if (!mounted || !_canLock(raceStartId)) return;

      final sheet = await _freshSheet(eventId, raceStartId);
      if (!mounted || sheet == null) return;
      if (pending.any((p) => !sheet.finishes.any((f) => f.id == p.id))) {
        _warn(
          'Uploaded finishes are still updating. Check the results and try again.',
        );
        return;
      }
      final unfinished = sheet.unscored;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Finalize Results?'),
          scrollable: true,
          content: Text(
            'This will lock the results and mark them ready for Clubspot export.\n\n'
            'You will not be able to edit results after finalizing.'
            '${unfinished.isEmpty ? '' : '\n\n${unfinished.length} checked-in '
                      '${unfinished.length == 1 ? 'boat has' : 'boats have'} no finish '
                      'and will be scored DNF: '
                      '${unfinished.map((c) => c.sailNumber).join(', ')}.'}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: FilledButton.styleFrom(backgroundColor: Colors.indigo),
              child: Text(unfinished.isEmpty ? 'FINALIZE' : 'DNF & FINALIZE'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
      final latest = await _freshSheet(eventId, raceStartId);
      if (!mounted || latest == null) return;
      if (!sheet.matches(latest)) {
        _warn(
          'Scores or check-ins changed. Review the updated results and confirm again.',
        );
        return;
      }
      if (unfinished.isNotEmpty) {
        // All rows have ids so the Supabase repository sends one upsert.
        // A weak connection cannot leave half of the DNF list written.
        final at = ref.read(clockProvider)();
        await ref
            .read(timingRepositoryProvider)
            .publishResults(raceStartId, [
              for (final c in unfinished)
                FinishRecord(
                  id: newRecordId(),
                  raceStartId: raceStartId,
                  boatCheckinId: c.id.isEmpty ? null : c.id,
                  sailNumber: c.sailNumber,
                  boatName: c.boatName,
                  finishTimestamp: at,
                  elapsedSeconds: 0,
                  letterScore: LetterScore.dnf,
                  position: 0,
                ),
            ])
            .timeout(offlineSendTimeout);
        if (!mounted || !_canLock(raceStartId)) return;
      }
      await ref
          .read(rcRaceRepositoryProvider)
          .finalizeResults(
            eventId,
            notes: _notesController.text.trim().isNotEmpty
                ? _notesController.text.trim()
                : null,
          )
          .timeout(offlineSendTimeout);
    } catch (_) {
      _warn(
        'Could not verify or finalize results. Check the connection and review scores before retrying.',
      );
    } finally {
      if (mounted) setState(() => _finalizing = false);
    }
  }
}

class _ResultsTable extends StatelessWidget {
  const _ResultsTable(this.results, this.waitingIds);

  final List<FinishRecord> results;
  final Set<String> waitingIds;

  @override
  Widget build(BuildContext context) {
    if (results.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Text('No finishes recorded'),
      );
    }
    final colors = Theme.of(context).colorScheme;
    final sorted = [...results]
      ..sort((a, b) {
        final aFin = a.letterScore == LetterScore.finished;
        final bFin = b.letterScore == LetterScore.finished;
        if (aFin != bFin) return aFin ? -1 : 1;
        return aFin
            ? a.position.compareTo(b.position)
            : a.sailNumber.compareTo(b.sailNumber);
      });

    return Table(
      columnWidths: const {
        0: IntrinsicColumnWidth(),
        2: IntrinsicColumnWidth(),
        3: IntrinsicColumnWidth(),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: TableBorder(
        horizontalInside: BorderSide(color: colors.outlineVariant),
      ),
      children: [
        TableRow(
          decoration: BoxDecoration(color: colors.surfaceContainerHighest),
          children: [
            for (final heading in ['Pos', 'Boat', 'Elapsed', 'Status'])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Text(
                  heading,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
        for (final f in sorted) _row(f, colors),
      ],
    );
  }

  TableRow _row(FinishRecord f, ColorScheme colors) {
    final finished = f.letterScore == LetterScore.finished;
    final elapsed = Duration(seconds: f.elapsedSeconds.toInt());
    final time =
        '${elapsed.inMinutes}:${(elapsed.inSeconds % 60).toString().padLeft(2, '0')}';
    return TableRow(
      children: [
        Center(
          child: Text(
            finished ? '${f.position}' : '—',
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          child: Text(
            '${f.sailNumber}${f.boatName.isNotEmpty ? ' — ${f.boatName}' : ''}'
            '${waitingIds.contains(f.id) ? ' · on this phone' : ''}',
            style: const TextStyle(fontSize: 13),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            finished ? time : '—',
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          decoration: BoxDecoration(
            color: finished
                ? colors.primaryContainer
                : colors.tertiaryContainer,
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            finished ? 'FIN' : f.letterScore.name.toUpperCase(),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: finished
                  ? colors.onPrimaryContainer
                  : colors.onTertiaryContainer,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: color,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(fontSize: 13, color: Colors.grey),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
