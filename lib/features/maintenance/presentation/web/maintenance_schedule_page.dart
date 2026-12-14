import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/maintenance_repository.dart';
import '../../domain/maintenance_templates.dart';
import '../maintenance_providers.dart';

class MaintenanceSchedulePage extends ConsumerStatefulWidget {
  const MaintenanceSchedulePage({super.key});

  @override
  ConsumerState<MaintenanceSchedulePage> createState() =>
      _MaintenanceSchedulePageState();
}

class _MaintenanceSchedulePageState
    extends ConsumerState<MaintenanceSchedulePage> {
  String _boatFilter = 'All';

  static final _boats = ['All', ...clubMaintenanceAssets.keys];

  @override
  Widget build(BuildContext context) {
    final scheduleAsync = ref.watch(scheduledMaintenanceProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            DropdownButton<String>(
              value: _boatFilter,
              items: _boats
                  .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                  .toList(),
              onChanged: (v) => setState(() => _boatFilter = v ?? 'All'),
            ),
            FilledButton.icon(
              onPressed: _addScheduledItem,
              icon: const Icon(Icons.add),
              label: const Text('Add Scheduled Item'),
            ),
            OutlinedButton.icon(
              key: const Key('add-from-templates'),
              onPressed: _addFromTemplates,
              icon: const Icon(Icons.playlist_add_check),
              label: const Text('Add from Templates'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Expanded(
          child: scheduleAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error: $e')),
            data: (items) {
              final filtered = _boatFilter == 'All'
                  ? items
                  : items.where((s) => s.boatName == _boatFilter).toList();

              if (filtered.isEmpty) {
                return const Center(
                    child: Text('No scheduled maintenance items.'));
              }

              // Group by boat
              final byBoat = <String, List<ScheduledMaintenance>>{};
              for (final item in filtered) {
                byBoat.putIfAbsent(item.boatName, () => []).add(item);
              }

              return ListView(
                children: byBoat.entries.expand((entry) {
                  return [
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        entry.key,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    ...entry.value.map((item) {
                      final overdue = item.nextDueAt != null &&
                          item.nextDueAt!.isBefore(DateTime.now());
                      return Card(
                        color: overdue ? Colors.red.shade50 : null,
                        child: ListTile(
                          title: Text(item.title),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.description),
                              Text(
                                'Every ${item.intervalDays} days',
                                style:
                                    Theme.of(context).textTheme.bodySmall,
                              ),
                              if (item.lastCompletedAt != null)
                                Text(
                                  'Last: ${DateFormat.yMMMd().format(item.lastCompletedAt!)}',
                                  style:
                                      Theme.of(context).textTheme.bodySmall,
                                ),
                              if (item.nextDueAt != null)
                                Text(
                                  'Next due: ${DateFormat.yMMMd().format(item.nextDueAt!)}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(
                                        color: overdue ? Colors.red : null,
                                        fontWeight: overdue
                                            ? FontWeight.bold
                                            : null,
                                      ),
                                ),
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const Icon(Icons.check_circle,
                                    color: Colors.green),
                                tooltip: 'Mark completed',
                                onPressed: () => _markCompleted(item),
                              ),
                              IconButton(
                                icon: const Icon(Icons.edit),
                                tooltip: 'Edit',
                                onPressed: () => _editItem(item),
                              ),
                              IconButton(
                                icon:
                                    const Icon(Icons.delete, color: Colors.red),
                                tooltip: 'Delete',
                                onPressed: () => _deleteItem(item),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ];
                }).toList(),
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _addScheduledItem() async {
    final result = await _showItemDialog(null);
    if (result != null) {
      await ref
          .read(maintenanceRepositoryProvider)
          .saveScheduledMaintenance(result);
    }
  }

  Future<void> _addFromTemplates() async {
    final existing = ref.read(scheduledMaintenanceProvider).value ?? const [];
    final picked = await showDialog<List<ScheduledMaintenance>>(
      context: context,
      builder: (_) => MaintenanceTemplatePicker(
        initialBoat: _boatFilter == 'All' ? null : _boatFilter,
        existing: existing,
      ),
    );
    if (picked == null || picked.isEmpty) return;
    final repo = ref.read(maintenanceRepositoryProvider);
    for (final item in picked) {
      await repo.saveScheduledMaintenance(item);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added ${picked.length} scheduled items')),
    );
  }

  Future<void> _editItem(ScheduledMaintenance item) async {
    final result = await _showItemDialog(item);
    if (result != null) {
      await ref
          .read(maintenanceRepositoryProvider)
          .saveScheduledMaintenance(result);
    }
  }

  Future<void> _markCompleted(ScheduledMaintenance item) async {
    final now = DateTime.now();
    final nextDue = now.add(Duration(days: item.intervalDays));
    await ref.read(maintenanceRepositoryProvider).saveScheduledMaintenance(
          item.copyWith(lastCompletedAt: now, nextDueAt: nextDue),
        );
  }

  Future<void> _deleteItem(ScheduledMaintenance item) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete?'),
        content: Text('Delete "${item.title}"?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Delete')),
        ],
      ),
    );
    if (confirm == true) {
      await ref
          .read(maintenanceRepositoryProvider)
          .deleteScheduledMaintenance(item.id);
    }
  }

  Future<ScheduledMaintenance?> _showItemDialog(
      ScheduledMaintenance? existing) async {
    final titleC = TextEditingController(text: existing?.title ?? '');
    final descC = TextEditingController(text: existing?.description ?? '');
    final intervalC = TextEditingController(
        text: existing?.intervalDays.toString() ?? '30');
    String boat = existing?.boatName ?? "Duncan's Watch";

    return showDialog<ScheduledMaintenance>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existing == null ? 'Add Scheduled Item' : 'Edit Item'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  // ignore: deprecated_member_use
                  value: boat,
                  decoration: const InputDecoration(labelText: 'Boat'),
                  items: _boats
                      .where((b) => b != 'All')
                      .map((b) =>
                          DropdownMenuItem(value: b, child: Text(b)))
                      .toList(),
                  onChanged: (v) =>
                      setDialogState(() => boat = v ?? boat),
                ),
                TextField(
                  controller: titleC,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                TextField(
                  controller: descC,
                  decoration:
                      const InputDecoration(labelText: 'Description'),
                ),
                TextField(
                  controller: intervalC,
                  decoration: const InputDecoration(
                      labelText: 'Interval (days)'),
                  keyboardType: TextInputType.number,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () {
                final interval =
                    int.tryParse(intervalC.text.trim()) ?? 30;
                final now = DateTime.now();
                final item = ScheduledMaintenance(
                  // Empty id inserts a new row (the database assigns a uuid).
                  id: existing?.id ?? '',
                  boatName: boat,
                  title: titleC.text.trim(),
                  description: descC.text.trim(),
                  intervalDays: interval,
                  lastCompletedAt: existing?.lastCompletedAt,
                  nextDueAt: existing?.nextDueAt ??
                      now.add(Duration(days: interval)),
                );
                Navigator.pop(ctx, item);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dialog to apply [maintenanceTemplates] to a club boat or equipment.
/// Pops the new schedule items (duplicates of [existing] are left out).
class MaintenanceTemplatePicker extends StatefulWidget {
  const MaintenanceTemplatePicker({
    super.key,
    this.initialBoat,
    this.existing = const [],
    this.now,
  });

  final String? initialBoat;
  final List<ScheduledMaintenance> existing;
  final DateTime? now;

  @override
  State<MaintenanceTemplatePicker> createState() =>
      _MaintenanceTemplatePickerState();
}

class _MaintenanceTemplatePickerState extends State<MaintenanceTemplatePicker> {
  late String _boat =
      widget.initialBoat ?? clubMaintenanceAssets.keys.first;
  late Set<String> _selected = _defaultsFor(_boat);

  bool _exists(MaintenanceTemplate t) => widget.existing.any(
        (s) =>
            s.boatName == _boat &&
            s.title.toLowerCase() == t.title.toLowerCase(),
      );

  Set<String> _defaultsFor(String boat) => {
        for (final t in templatesFor(assetKindFor(boat)))
          if (!widget.existing.any(
            (s) =>
                s.boatName == boat &&
                s.title.toLowerCase() == t.title.toLowerCase(),
          ))
            t.id,
      };

  @override
  Widget build(BuildContext context) {
    final templates = templatesFor(assetKindFor(_boat));
    return AlertDialog(
      title: const Text('Add from Templates'),
      content: SizedBox(
        width: 480,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<String>(
              // ignore: deprecated_member_use
              value: _boat,
              decoration: const InputDecoration(labelText: 'Boat or equipment'),
              items: clubMaintenanceAssets.keys
                  .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                  .toList(),
              onChanged: (v) => setState(() {
                _boat = v ?? _boat;
                _selected = _defaultsFor(_boat);
              }),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final t in templates)
                    CheckboxListTile(
                      key: Key('template-${t.id}'),
                      value: _selected.contains(t.id),
                      onChanged: _exists(t)
                          ? null
                          : (v) => setState(() => v == true
                              ? _selected.add(t.id)
                              : _selected.remove(t.id)),
                      title: Text(t.title),
                      subtitle: Text(
                        _exists(t)
                            ? 'Already scheduled'
                            : 'Every ${t.intervalDays} days',
                      ),
                      dense: true,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('apply-templates'),
          onPressed: _selected.isEmpty
              ? null
              : () {
                  final now = widget.now ?? DateTime.now();
                  final items = [
                    for (final t in templates)
                      if (_selected.contains(t.id))
                        scheduleFromTemplate(
                          t,
                          _boat,
                          now: now,
                          existing: widget.existing,
                        ),
                  ].whereType<ScheduledMaintenance>().toList();
                  Navigator.pop(context, items);
                },
          child: Text('Add ${_selected.length}'),
        ),
      ],
    );
  }
}
