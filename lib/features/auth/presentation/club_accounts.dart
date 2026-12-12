import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpyc_raceday/core/backend_providers.dart';
import 'package:raceday_domain/data.dart';

final _accounts = FutureProvider.autoDispose((ref) async {
  final club = await ref.watch(currentClubProvider.future);
  if (club == null) throw StateError('No club');
  final db = ref.watch(supabaseClientProvider);
  final rows =
      await db.rpc('club_accounts', params: {'p_club': club.id}) as List;
  return rows.cast<Map<String, dynamic>>();
});

class ClubAccounts extends ConsumerWidget {
  const ClubAccounts({super.key});

  Future<void> edit(
    BuildContext context,
    WidgetRef ref,
    Map<String, dynamic> row,
  ) async {
    final roles = Set<String>.from(row['assigned'] as List);
    final save = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: Text(row['address'] as String),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final role in AppRole.values)
                  CheckboxListTile(
                    title: Text(role.wire.replaceAll('_', ' ')),
                    value: roles.contains(role.wire),
                    onChanged: (enabled) => refresh(() {
                      if (enabled == true) {
                        roles.add(role.wire);
                      } else {
                        roles.remove(role.wire);
                      }
                    }),
                  ),
                const Text('Clearing every role removes club access.'),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(roles.isEmpty ? 'Remove access' : 'Save roles'),
            ),
          ],
        ),
      ),
    );
    if (save != true || !context.mounted) return;
    try {
      final club = ref.read(currentClubProvider).requireValue!;
      await ref
          .read(supabaseClientProvider)
          .rpc(
            'assign_club_roles',
            params: {
              'p_club': club.id,
              'p_user': row['account_id'],
              'p_roles': roles.toList(),
            },
          );
      if (context.mounted) ref.invalidate(_accounts);
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not save roles. Refresh and retry.'),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(authUserProvider).value?.id;
    return Column(
      children: [
        ListTile(
          title: const Text('Club access'),
          trailing: IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh accounts',
            onPressed: () => ref.invalidate(_accounts),
          ),
        ),
        Expanded(
          child: ref
              .watch(_accounts)
              .when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => const Center(
                  child: Text('Could not load verified accounts.'),
                ),
                data: (rows) => ListView(
                  children: [
                    for (final row in rows)
                      ListTile(
                        title: Text(row['address'] as String),
                        subtitle: Text(
                          (row['assigned'] as List).isEmpty
                              ? 'Awaiting approval'
                              : (row['assigned'] as List).join(', '),
                        ),
                        trailing: row['account_id'] == id
                            ? const Text('You')
                            : IconButton(
                                icon: const Icon(Icons.edit_outlined),
                                tooltip: 'Edit roles',
                                onPressed: () => edit(context, ref, row),
                              ),
                      ),
                  ],
                ),
              ),
        ),
      ],
    );
  }
}
