import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/race_control.dart';
import '../data/models/race_session.dart';

/// Asks the RC to confirm, then cancels the race and resets it to a clean
/// setup ([RaceControl.cancelAndReset]). Returns true once it is done.
Future<bool> confirmCancelAndReset(
  BuildContext context,
  WidgetRef ref,
  RaceSession session,
) async {
  final inProgress = !{
    RaceSessionStatus.setup,
    RaceSessionStatus.abandoned,
    RaceSessionStatus.finalized,
  }.contains(session.status);
  var clearCheckins = false;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) => AlertDialog(
        scrollable: true,
        title: const Text('Cancel & reset race?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [
                if (inProgress)
                  'The race is abandoned first: start sequences, finishing '
                      'and boat tracking stop on every phone and the fleet '
                      'is told.',
                '${inProgress ? 'Then every' : 'Every'} start, finish, '
                    'broadcast and track from this run is deleted and the '
                    'race goes back to Setup. This cannot be undone.',
                if (session.isDemo)
                  'Demo race: the sample boats are checked in again.',
              ].join('\n\n'),
            ),
            if (!session.isDemo)
              CheckboxListTile(
                key: const Key('reset_clear_checkins'),
                contentPadding: EdgeInsets.zero,
                value: clearCheckins,
                onChanged: (v) => setState(() => clearCheckins = v ?? false),
                title: const Text('Also clear boat check-ins'),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep race'),
          ),
          FilledButton(
            key: const Key('confirm_cancel_reset'),
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('CANCEL & RESET'),
          ),
        ],
      ),
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  final messenger = ScaffoldMessenger.maybeOf(context);
  try {
    await ref
        .read(raceControlProvider)
        .cancelAndReset(session, clearCheckins: clearCheckins);
    messenger?.showSnackBar(
      const SnackBar(content: Text('Race cancelled and reset to Setup')),
    );
    return true;
  } catch (e) {
    messenger?.showSnackBar(
      SnackBar(content: Text('Reset failed: $e'), backgroundColor: Colors.red),
    );
    return false;
  }
}
