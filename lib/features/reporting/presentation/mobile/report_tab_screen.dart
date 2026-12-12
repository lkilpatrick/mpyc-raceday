import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/race_day_lookup.dart';
import '../../../incidents/data/models/race_incident.dart';
import '../../../incidents/presentation/incidents_providers.dart';
import '../../../maintenance/presentation/maintenance_providers.dart';

/// Report tab: quick access to file a protest or report a maintenance issue.
class ReportTabScreen extends ConsumerStatefulWidget {
  const ReportTabScreen({super.key});

  @override
  ConsumerState<ReportTabScreen> createState() => _ReportTabScreenState();
}

class _ReportTabScreenState extends ConsumerState<ReportTabScreen> {
  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        // ── File a Protest ──
        _ReportCard(
          icon: Icons.gavel,
          color: Colors.red,
          title: 'File a Protest',
          subtitle: 'Report a racing incident or rule violation',
          onTap: _openProtest,
        ),
        const SizedBox(height: 8),

        // ── Report Maintenance Issue ──
        _ReportCard(
          icon: Icons.build,
          color: Colors.orange,
          title: 'Report Maintenance Issue',
          subtitle: 'Report a boat or equipment problem',
          onTap: () => context.push('/maintenance/report'),
        ),
        const SizedBox(height: 20),

        // ── Recent Reports ──
        Text('Recent Reports',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),

        // Recent incidents
        _RecentIncidents(),
        const SizedBox(height: 8),

        // Recent maintenance
        _RecentMaintenance(),
      ],
    );
  }

  Future<void> _openProtest() async {
    // Attach the protest to today's event.
    final event = (await raceDayLookup(ref)).event;

    if (!mounted) return;

    if (event != null) {
      unawaited(context.push('/incidents/report/${event.id}'));
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('No race event today to file a protest against')),
      );
    }
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: color.withAlpha(25),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 28),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 16)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style:
                            TextStyle(fontSize: 13, color: Colors.grey.shade600)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentIncidents extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(allIncidentsProvider).value ?? const [];
    final recent = ([...all]
          ..sort((a, b) => b.reportedAt.compareTo(a.reportedAt)))
        .take(3)
        .toList();
    if (recent.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(Icons.gavel, size: 18, color: Colors.grey.shade400),
              const SizedBox(width: 8),
              const Text('No recent incidents',
                  style: TextStyle(color: Colors.grey, fontSize: 13)),
            ],
          ),
        ),
      );
    }

    return Column(
      children: recent.map((i) {
        final desc = i.description;
        final status = i.status.name;
        final timeStr = '${i.reportedAt.month}/${i.reportedAt.day}';
        return Card(
          child: ListTile(
            dense: true,
            leading: Icon(Icons.gavel,
                size: 18,
                color: i.status == RaceIncidentStatus.resolved
                    ? Colors.green
                    : Colors.red),
            title: Text(
              desc.length > 60 ? '${desc.substring(0, 60)}...' : desc,
              style: const TextStyle(fontSize: 13),
            ),
            subtitle:
                Text('$status · $timeStr', style: const TextStyle(fontSize: 11)),
            trailing: const Icon(Icons.chevron_right, size: 18),
            onTap: () => context.push('/incidents/detail/${i.id}'),
          ),
        );
      }).toList(),
    );
  }
}

class _RecentMaintenance extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(maintenanceRequestsProvider).value ?? const [];
    final recent = ([...all]
          ..sort((a, b) => b.reportedAt.compareTo(a.reportedAt)))
        .take(3)
        .toList();
    if (recent.isEmpty) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(Icons.build, size: 18, color: Colors.grey.shade400),
              const SizedBox(width: 8),
              const Text('No recent maintenance reports',
                  style: TextStyle(color: Colors.grey, fontSize: 13)),
            ],
          ),
        ),
      );
    }

    return Column(
      children: recent.map((r) {
        final priority = r.priority.name;
        final priorityColor = switch (priority) {
          'critical' => Colors.red,
          'high' => Colors.deepOrange,
          'medium' => Colors.orange,
          _ => Colors.green,
        };
        return Card(
          child: ListTile(
            dense: true,
            leading: Icon(Icons.circle, size: 12, color: priorityColor),
            title: Text(r.title, style: const TextStyle(fontSize: 13)),
            subtitle: Text('$priority · ${r.status.name}',
                style: const TextStyle(fontSize: 11)),
            trailing: const Icon(Icons.chevron_right, size: 18),
            onTap: () => context.push('/maintenance/detail/${r.id}'),
          ),
        );
      }).toList(),
    );
  }
}
