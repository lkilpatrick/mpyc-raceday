import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:mpyc_raceday/core/app_config.dart';
import 'package:mpyc_raceday/core/backend_providers.dart';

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

  String? get _manualSyncUrl => AppConfig.manualSyncUrl;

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
                const Icon(Icons.autorenew, size: 16),
                const SizedBox(width: 4),
                Text(
                  'Auto-refresh enabled',
                  style: Theme.of(context).textTheme.bodySmall,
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
            FilledButton.icon(
              onPressed: _syncing ? null : _syncNow,
              icon: _syncing
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.sync),
              label: Text(_syncing ? 'Syncing...' : 'Sync Now'),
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
                      'new ${row['newCount'] ?? 0} • updated ${row['updatedCount'] ?? 0} • unchanged ${row['unchangedCount'] ?? 0}',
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

  Future<void> _syncNow() async {
    final url = _manualSyncUrl;
    if (url == null || url.isEmpty) {
      setState(() => _syncMessage = 'Missing MANUAL_SYNC_URL configuration.');
      return;
    }

    setState(() {
      _syncing = true;
      _syncMessage = null;
    });

    try {
      final token = ref
          .read(supabaseClientProvider)
          .auth
          .currentSession
          ?.accessToken;
      final response = await http.post(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
        body: jsonEncode(const <String, dynamic>{}),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        setState(() {
          _syncMessage =
              'Sync complete: new ${body['newCount'] ?? 0}, updated ${body['updatedCount'] ?? 0}, unchanged ${body['unchangedCount'] ?? 0}';
        });
      } else {
        setState(() {
          _syncMessage =
              'Sync failed (${response.statusCode}): ${response.body}';
        });
      }
    } catch (error) {
      setState(() => _syncMessage = 'Sync failed: $error');
    } finally {
      if (mounted) {
        setState(() => _syncing = false);
      }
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
