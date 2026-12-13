import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpyc_raceday/core/backend_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FunctionException;

/// Recent Clubspot member-sync runs: `server_logs` rows of kind
/// `member_sync`, newest first, with the run's counts in `details`.
final memberSyncLogsProvider =
    StreamProvider.autoDispose<List<Map<String, dynamic>>>((ref) async* {
      final club = await ref.watch(currentClubProvider.future);
      if (club == null) {
        yield const [];
        return;
      }
      yield* ref
          .watch(supabaseClientProvider)
          .from('server_logs')
          .stream(primaryKey: ['id'])
          .eq('club_id', club.id)
          .order('created_at', ascending: false)
          .limit(200)
          .map(
            (rows) => rows
                .where((r) => r['kind'] == 'member_sync')
                .take(30)
                .map(
                  (r) => <String, dynamic>{
                    ...?(r['details'] as Map?)?.cast<String, dynamic>(),
                    'timestamp': r['created_at'],
                    'status': r['status'],
                  },
                )
                .toList(),
          );
    });

class SyncDashboardPanel extends ConsumerStatefulWidget {
  const SyncDashboardPanel({super.key});

  @override
  ConsumerState<SyncDashboardPanel> createState() => _SyncDashboardPanelState();
}

class _SyncDashboardPanelState extends ConsumerState<SyncDashboardPanel> {
  bool _syncing = false;
  String? _syncMessage;

  @override
  Widget build(BuildContext context) {
    final snapshot = ref.watch(memberSyncLogsProvider);
    return Builder(
      builder: (context) {
        final docs = snapshot.value ?? const <Map<String, dynamic>>[];
        final latest = docs.isNotEmpty ? docs.first : null;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Member Sync Dashboard',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh history',
                  onPressed: () => ref.invalidate(memberSyncLogsProvider),
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _MetricCard(
                  label: 'Last Sync',
                  value: _formatTimestamp(latest?['timestamp']),
                ),
                _MetricCard(label: 'New', value: '${latest?['newCount'] ?? 0}'),
                _MetricCard(
                  label: 'Updated',
                  value: '${latest?['updatedCount'] ?? 0}',
                ),
                _MetricCard(
                  label: 'Unchanged',
                  value: '${latest?['unchangedCount'] ?? 0}',
                ),
              ],
            ),
            if (_syncMessage != null) ...[
              const SizedBox(height: 8),
              Text(_syncMessage!),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _syncing ? null : () => _preview(false),
                  icon: const Icon(Icons.sync),
                  label: Text(
                    _syncing ? 'Checking roster...' : 'Preview Clubspot import',
                  ),
                ),
                OutlinedButton(
                  onPressed: _syncing ? null : () => _preview(true),
                  child: const Text('Try sample preview'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Sample mode uses five fictional people. No API key or changes to club data.',
            ),
            const SizedBox(height: 16),
            Text(
              'Sync History (Last 30)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.separated(
                itemCount: docs.length,
                separatorBuilder: (_, index) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final row = docs[index];
                  final errors = (row['errors'] as List?) ?? const [];
                  return ListTile(
                    title: Text(_formatTimestamp(row['timestamp'])),
                    subtitle: Text(
                      'new ${row['newCount'] ?? 0} • updated ${row['updatedCount'] ?? 0} • unchanged ${row['unchangedCount'] ?? 0}, held ${row['heldCount'] ?? 0}',
                    ),
                    trailing: errors.isEmpty
                        ? const Icon(Icons.check_circle, color: Colors.green)
                        : Tooltip(
                            message: errors.join('\n'),
                            child: Icon(
                              Icons.error,
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Future<Map<String, dynamic>> _call(String action, [String? preview]) async {
    final response = await ref
        .read(supabaseClientProvider)
        .functions
        .invoke(
          'clubspot-roster',
          body: {'action': action, 'preview': ?preview},
        );
    return response.data as Map<String, dynamic>;
  }

  Future<void> _preview(bool sample) async {
    setState(() {
      _syncing = true;
      _syncMessage = null;
    });
    try {
      final data = await _call(sample ? 'sample' : 'preview');
      if (!mounted) return;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (_) => RosterPreview(data: data, sample: sample),
      );
      if (!mounted || sample || confirm != true) return;
      final result = await _call('apply', data['preview'] as String);
      if (!mounted) return;
      ref.invalidate(memberSyncLogsProvider);
      _syncMessage = 'Import complete. ${rosterCounts(result)}';
    } on FunctionException catch (e) {
      _syncMessage = switch (e.status) {
        401 => 'Sign in again to continue.',
        403 => 'A verified club administrator must run the preview.',
        422 => 'Save a Clubspot key and club ID in System Settings first.',
        409 => 'The roster changed. Preview it again before importing.',
        502 =>
          'Could not fetch a complete Clubspot roster. Check the key and club ID.',
        _ => 'Could not complete the import. Refresh history before retrying.',
      };
    } catch (_) {
      _syncMessage = 'Connection interrupted. Refresh history before retrying.';
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  String _formatTimestamp(Object? value) {
    final t = value is String ? DateTime.tryParse(value) : null;
    if (t != null) return t.toLocal().toString();
    return '—';
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 180,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 4),
              Text(value, style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
        ),
      ),
    );
  }
}

String rosterCounts(Map<String, dynamic> data) =>
    "${data['newCount']} new, ${data['updatedCount']} updated, ${data['unchangedCount']} unchanged, ${data['heldCount']} held";

class RosterPreview extends StatelessWidget {
  const RosterPreview({required this.data, required this.sample, super.key});
  final Map<String, dynamic> data;
  final bool sample;

  @override
  Widget build(BuildContext context) {
    final review = (data['review'] as List?) ?? const [];
    return AlertDialog(
      title: Text(sample ? 'Sample roster preview' : 'Review Clubspot import'),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                rosterCounts(data),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Text(
                sample
                    ? 'Fictional data only. Nothing will be saved.'
                    : 'Only eligible active members are added or updated. No logins, roles or deletions. Held entries are kept privately for review.',
              ),
              if (review.isNotEmpty) ...[
                const Divider(),
                const Text('Review these IDs in Clubspot'),
                for (final item in review)
                  SelectableText("${item['id']} - ${item['reason']}"),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(sample ? 'Close' : 'Cancel'),
        ),
        if (!sample && data['preview'] is String)
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm import'),
          ),
      ],
    );
  }
}
