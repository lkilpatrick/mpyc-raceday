import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../application/finish_outbox.dart';
import '../../data/models/timing_models.dart';
import '../timing_providers.dart';

/// A refused result stays visible even when the app was on another screen
/// when the background upload ran. Only the committee can clear or retry it.
class FinishSyncStatus extends ConsumerWidget {
  const FinishSyncStatus({super.key, required this.raceStartId});

  final String raceStartId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(finishOutboxProvider);
    final waiting = queue.waiting.where((f) => f.raceStartId == raceStartId);
    final rejected = queue.rejectedFor(raceStartId);
    if (waiting.isEmpty && rejected.isEmpty && !queue.storageFailed) {
      return const SizedBox.shrink();
    }
    final saved = ref.watch(finishRecordsProvider(raceStartId)).value;
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (queue.storageFailed)
          Card(
            color: colors.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                'Device storage failed. Keep the app open and copy the finish sheet to paper.',
                style: TextStyle(color: colors.onErrorContainer),
              ),
            ),
          )
        else if (waiting.isNotEmpty)
          Card(
            color: colors.secondaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(
                    Icons.cloud_upload_outlined,
                    color: colors.onSecondaryContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${waiting.length} ${waiting.length == 1 ? "finish" : "finishes"} on this phone. '
                      'Will sync automatically when connected.',
                      style: TextStyle(color: colors.onSecondaryContainer),
                    ),
                  ),
                ],
              ),
            ),
          ),
        for (final record in rejected)
          _RejectedFinish(
            key: ValueKey(record.id),
            record: record,
            alreadyScored: saved?.any((r) => r.sailNumber == record.sailNumber),
          ),
      ],
    );
  }
}

class _RejectedFinish extends ConsumerWidget {
  const _RejectedFinish({
    super.key,
    required this.record,
    required this.alreadyScored,
  });

  final FinishRecord record;
  final bool? alreadyScored;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).colorScheme;
    final time = DateFormat(
      'HH:mm:ss.SSS',
    ).format(record.finishTimestamp.toLocal());
    final result = record.letterScore == LetterScore.finished
        ? 'Place ${record.position}'
        : record.letterScore.name.toUpperCase();
    return Card(
      color: colors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Sail ${record.sailNumber} needs review',
              style: TextStyle(
                color: colors.onErrorContainer,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$result · $time\n'
              '${alreadyScored == true ? "A score already exists. Check it before discarding this copy." : "The server refused this result. Copy it to the paper sheet before proceeding."}',
              style: TextStyle(color: colors.onErrorContainer),
            ),
            Wrap(
              children: [
                if (alreadyScored == false)
                  TextButton.icon(
                    onPressed: () async {
                      final queue = ref.read(finishOutboxProvider.notifier);
                      await queue.add(record);
                      await queue.flush();
                    },
                    icon: const Icon(Icons.refresh),
                    label: const Text('Retry'),
                  ),
                TextButton(
                  onPressed: () async {
                    final discard = await showDialog<bool>(
                      context: context,
                      builder: (context) => AlertDialog(
                        title: Text(
                          'Discard local result for ${record.sailNumber}?',
                        ),
                        content: Text(
                          '$result · $time\nCheck your paper sheet first. '
                          'This removes the copy on this phone only.',
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.pop(context, true),
                            child: const Text('Discard'),
                          ),
                        ],
                      ),
                    );
                    if (discard == true && context.mounted) {
                      await ref
                          .read(finishOutboxProvider.notifier)
                          .remove(record.id);
                    }
                  },
                  child: const Text('Discard local copy'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
