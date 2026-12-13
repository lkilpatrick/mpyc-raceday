import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:raceday_domain/data.dart';

import '../../../../core/race_day_providers.dart';

class LeaderboardScreen extends ConsumerWidget {
  const LeaderboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Inside the mobile shell this is a tab (the shell supplies the app
    // bar). Opened on its own via /leaderboard it needs its own app bar and
    // back button, and a solid background instead of the burgee art.
    if (Scaffold.maybeOf(context) == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Leaderboard')),
        body: _buildBody(context, ref),
      );
    }
    return _buildBody(context, ref);
  }

  Widget _buildBody(BuildContext context, WidgetRef ref) {
    final eventAsync = ref.watch(todaysEventProvider);
    return Column(
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => context.push('/race-results-history'),
            icon: const Icon(Icons.history),
            label: const Text('Past Races'),
          ),
        ),
        Expanded(child: _buildCurrentResults(context, ref, eventAsync)),
      ],
    );
  }

  Widget _buildCurrentResults(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<RaceEvent?> eventAsync,
  ) {
    return Builder(
      builder: (context) {
        if (eventAsync.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        final event = eventAsync.value;
        if (event == null) {
          return _emptyState(
            icon: Icons.event_busy,
            title: 'No race event today',
            subtitle: 'Scoring will be available on race day',
          );
        }

        final eventId = event.id;
        final eventName = event.name.isEmpty ? 'Race Day' : event.name;
        final raceStartId = event.raceStartId ?? '';
        final status = event.sessionStatus.wire;

        // Pre-race states — show a friendly waiting screen
        final isPreRace = [
          'setup',
          'checkin_open',
          'start_pending',
        ].contains(status);

        return Column(
          children: [
            // Event header
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.indigo.shade50,
                border: Border(
                  bottom: BorderSide(color: Colors.indigo.shade100),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.leaderboard, color: Colors.indigo, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          eventName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          _statusLabel(status),
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            // Results
            Expanded(
              child: isPreRace
                  ? _preRaceState(status)
                  : raceStartId.isNotEmpty
                  ? _buildFinishResults(context, ref, raceStartId, status)
                  : _buildRaceStartFinder(context, ref, eventId, status),
            ),
          ],
        );
      },
    );
  }

  /// Find race starts for the event and show their finish records.
  Widget _buildRaceStartFinder(
    BuildContext context,
    WidgetRef ref,
    String eventId,
    String status,
  ) {
    final docs = ref.watch(eventStartsProvider(eventId)).value ?? const [];
    if (docs.isEmpty) {
      return _emptyState(
        icon: Icons.hourglass_empty,
        title: 'No races started yet',
        subtitle: 'Results will appear once a race starts',
      );
    }
    // Use the most recent race start
    return _buildFinishResults(context, ref, docs.last.id, status);
  }

  /// Show finish records for a given raceStartId from the top-level
  /// `finish_records` collection.
  Widget _buildFinishResults(
    BuildContext context,
    WidgetRef ref,
    String raceStartId,
    String status,
  ) {
    final finishes = ref.watch(finishesForStartProvider(raceStartId));
    return Builder(
      builder: (context) {
        if (finishes.isLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        final docs = finishes.value ?? const <FinishRecord>[];
        if (docs.isEmpty) {
          return _emptyState(
            icon: Icons.hourglass_empty,
            title: 'No finishes recorded yet',
            subtitle: 'Results will appear as boats cross the line',
          );
        }

        // Sort by position client-side
        final sorted = [...docs]
          ..sort((a, b) => (a.position ?? 999).compareTo(b.position ?? 999));

        return ListView.builder(
          padding: const EdgeInsets.all(8),
          itemCount: sorted.length + 1, // +1 for status footer
          itemBuilder: (_, i) {
            // Status footer — fills empty space and shows race state
            if (i == sorted.length) {
              return _buildStatusFooter(status);
            }
            final d = sorted[i];
            final sail = d.sailNumber.isEmpty ? '?' : d.sailNumber;
            final boat = d.boatName;
            final elapsed = d.elapsedSeconds ?? 0;
            final corrected = d.correctedSeconds;
            final letterScore = d.code.name;
            final pos = d.position ?? (i + 1);
            final isFinished = letterScore == 'finished';

            return Card(
              color: pos <= 3 && isFinished
                  ? [
                      Colors.amber.shade50,
                      Colors.grey.shade100,
                      Colors.orange.shade50,
                    ][pos - 1]
                  : null,
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: pos <= 3 && isFinished
                      ? [
                          Colors.amber,
                          Colors.grey.shade400,
                          Colors.orange,
                        ][pos - 1]
                      : isFinished
                      ? Colors.indigo.shade100
                      : Colors.red.shade100,
                  child: isFinished
                      ? Text(
                          '$pos',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: pos <= 3 ? Colors.white : Colors.indigo,
                          ),
                        )
                      : Text(
                          letterScore.toUpperCase().substring(0, 3),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.red,
                          ),
                        ),
                ),
                title: Text(
                  boat.isNotEmpty ? '$sail — $boat' : 'Sail $sail',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: isFinished
                    ? Text(
                        'Elapsed: ${_formatSeconds(elapsed.toInt())}'
                        '${corrected != null ? ' • Corrected: ${_formatSeconds(corrected.toInt())}' : ''}',
                        style: const TextStyle(fontSize: 12),
                      )
                    : Text(
                        letterScore.toUpperCase(),
                        style: const TextStyle(fontSize: 12, color: Colors.red),
                      ),
                trailing: isFinished
                    ? Text(
                        _formatFinishTime(d),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                        ),
                      )
                    : null,
              ),
            );
          },
        );
      },
    );
  }

  Widget _preRaceState(String status) {
    final (icon, label, sublabel) = switch (status) {
      'setup' => (
        Icons.settings,
        'Setting Up',
        'The race committee is preparing the event',
      ),
      'checkin_open' => (
        Icons.how_to_reg,
        'Check-In Open',
        'Boats are checking in — scoring starts after the race begins',
      ),
      'start_pending' => (
        Icons.timer,
        'Start Pending',
        'The start sequence will begin shortly',
      ),
      _ => (
        Icons.hourglass_empty,
        'Preparing',
        'Results will appear once the race starts',
      ),
    };

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.amber.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 48, color: Colors.amber.shade700),
            ),
            const SizedBox(height: 20),
            Text(
              label,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.amber.shade700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              sublabel,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, color: Colors.grey.shade600),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
          ),
        ],
      ),
    );
  }

  String _formatFinishTime(FinishRecord d) {
    final ft = d.finishedAt;
    return ft == null ? '' : DateFormat.Hms().format(ft.toLocal());
  }

  String _formatSeconds(int totalSeconds) {
    final h = totalSeconds ~/ 3600;
    final m = (totalSeconds % 3600) ~/ 60;
    final s = totalSeconds % 60;
    if (h > 0) {
      return '${h}h ${m.toString().padLeft(2, '0')}m ${s.toString().padLeft(2, '0')}s';
    }
    return '${m}m ${s.toString().padLeft(2, '0')}s';
  }

  String _statusLabel(String status) => switch (status) {
    'setup' => 'Setting up',
    'checkin_open' => 'Check-in open',
    'start_pending' => 'Start pending',
    'running' => 'Race in progress',
    'scoring' => 'Scoring',
    'review' => 'Under review',
    'finalized' => 'Results final',
    'abandoned' => 'Abandoned',
    _ => status,
  };

  Widget _buildStatusFooter(String status) {
    final (icon, label, color) = switch (status) {
      'review' => (
        Icons.rate_review,
        'Results under review by RC',
        Colors.purple,
      ),
      'finalized' => (Icons.check_circle, 'Results finalized', Colors.green),
      'abandoned' => (Icons.cancel, 'Race was abandoned', Colors.red),
      'scoring' => (Icons.sports_score, 'Scoring in progress', Colors.blue),
      _ => (Icons.sailing, 'Race in progress', Colors.green),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: color.withValues(alpha: 0.7)),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: color.withValues(alpha: 0.7),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
