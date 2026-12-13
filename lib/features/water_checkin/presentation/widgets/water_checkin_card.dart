import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mpyc_raceday/core/race_day_providers.dart';
import 'package:mpyc_raceday/features/auth/data/auth_providers.dart';

import '../../data/water_checkin_service.dart';
import '../water_checkin_providers.dart';

/// Shared On-Water Safety Check-In / Check-Out card for Skipper, Crew, and RC.
///
/// Lets the user tap to mark themselves On Water (check in) or Back Ashore
/// (check out), schedules a 30-minute safety check-in reminder anchored to the
/// first check-in of the day, and opens a live On/Off Water roster sheet.
class WaterCheckinCard extends ConsumerStatefulWidget {
  const WaterCheckinCard({
    super.key,
    required this.role,
    this.allowRcOverride = false,
  });

  /// `'skipper'`, `'crew'`, or `'rc'`.
  final String role;

  /// When true (RC mode), shows a "Mark Ashore" action for other sailors.
  final bool allowRcOverride;

  @override
  ConsumerState<WaterCheckinCard> createState() => _WaterCheckinCardState();
}

class _WaterCheckinCardState extends ConsumerState<WaterCheckinCard> {
  bool _busy = false;

  Future<void> _toggleCheckin({
    required WaterCheckin? mine,
    required DateTime? firstCheckin,
  }) async {
    final clubId = ref.read(currentClubIdProvider);
    final userId = ref.read(currentUidProvider);
    if (clubId == null || userId == null) return;

    setState(() => _busy = true);
    try {
      final service = ref.read(waterCheckinServiceProvider);
      if (mine != null && mine.isOnWater) {
        await service.checkOutOffWater(checkinId: mine.id, isSelf: true);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Checked out — marked safely back ashore.'),
            ),
          );
        }
      } else {
        final member = ref.read(currentUserProvider).value;
        final profile = ref.read(myProfileProvider).value;
        final eventId = ref.read(todaysEventProvider).value?.id;
        final displayName = member != null
            ? '${member.firstName} ${member.lastName}'.trim()
            : (profile?.displayName ?? '');
        final boatName =
            profile?.boatLabel ?? member?.boatName ?? '';
        final sailNumber =
            profile?.sailNumber ?? member?.sailNumber ?? '';

        await service.checkInOnWater(
          clubId: clubId,
          userId: userId,
          memberName: displayName.isEmpty ? 'Member' : displayName,
          role: widget.role,
          eventId: eventId,
          boatName: boatName,
          sailNumber: sailNumber,
          firstCheckinToday: firstCheckin,
          onForegroundAlert: _showForegroundCheckinReminder,
        );
        if (mounted) {
          final anchor = firstCheckin ?? DateTime.now();
          final alertAt = WaterCheckinService.computeAlertTime(
            firstCheckinAt: anchor,
            now: DateTime.now(),
          );
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Checked in on water. Safety reminder set for ${DateFormat.jm().format(alertAt.toLocal())}.',
              ),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update water check-in: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showForegroundCheckinReminder() {
    if (!mounted) return;
    final mine = ref.read(myWaterCheckinProvider);
    if (mine == null || !mine.isOnWater) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.notifications_active, color: Colors.orange),
            SizedBox(width: 8),
            Expanded(child: Text('30-Minute Water Check-In')),
          ],
        ),
        content: const Text(
          'It has been 30 minutes since the first on-water check-in. '
          'Tap "Check Out (Ashore)" once you are safely back on shore, '
          'or stay marked On Water if you are still out.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Still On Water'),
          ),
          FilledButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              _toggleCheckin(
                mine: mine,
                firstCheckin: ref.read(firstWaterCheckinTimeProvider),
              );
            },
            icon: const Icon(Icons.logout, size: 18),
            label: const Text('Check Out (Ashore)'),
          ),
        ],
      ),
    );
  }

  void _openRosterSheet(List<WaterCheckin> all) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetCtx) => _WaterRosterSheet(
        checkins: all,
        allowRcOverride: widget.allowRcOverride,
        onMarkAshore: (c) async {
          await ref
              .read(waterCheckinServiceProvider)
              .checkOutOffWater(checkinId: c.id, isSelf: false);
          if (sheetCtx.mounted) {
            ScaffoldMessenger.of(sheetCtx).showSnackBar(
              SnackBar(content: Text('${c.memberName} marked ashore.')),
            );
          }
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allAsync = ref.watch(todaysWaterCheckinsProvider);
    final all = allAsync.value ?? const <WaterCheckin>[];
    final mine = ref.watch(myWaterCheckinProvider);
    final firstCheckin = ref.watch(firstWaterCheckinTimeProvider);

    final onWater = all.where((c) => c.isOnWater).toList();
    final offWater = all.where((c) => !c.isOnWater).toList();
    final isOnWater = mine?.isOnWater == true;

    final alertDue = firstCheckin != null &&
        DateTime.now().isAfter(
          firstCheckin.add(WaterCheckinService.defaultAlertDelay),
        );

    return Card(
      color: isOnWater ? Colors.teal.shade50 : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isOnWater ? Colors.teal.shade300 : Colors.grey.shade200,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isOnWater ? Icons.waves : Icons.anchor,
                  color: isOnWater ? Colors.teal.shade700 : Colors.blueGrey,
                  size: 20,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'On-Water Safety Check-In',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
                InkWell(
                  onTap: () => _openRosterSheet(all),
                  borderRadius: BorderRadius.circular(12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _CountPill(
                        label: '${onWater.length} On Water',
                        color: Colors.teal,
                      ),
                      const SizedBox(width: 4),
                      _CountPill(
                        label: '${offWater.length} Ashore',
                        color: Colors.green,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (isOnWater) ...[
              Text(
                'You checked in at ${DateFormat.jm().format(mine!.checkedInAt.toLocal())}'
                '${alertDue ? ' · 30m check-in alert active' : ' · 30m reminder scheduled'}',
                style: TextStyle(
                  fontSize: 12,
                  color: alertDue
                      ? Colors.orange.shade800
                      : Colors.teal.shade800,
                  fontWeight: alertDue ? FontWeight.w600 : FontWeight.normal,
                ),
              ),
              const SizedBox(height: 8),
            ] else if (mine != null && mine.checkedOutAt != null) ...[
              Text(
                'Checked out (ashore) at ${DateFormat.jm().format(mine.checkedOutAt!.toLocal())}',
                style: TextStyle(fontSize: 12, color: Colors.green.shade700),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _busy
                        ? null
                        : () => _toggleCheckin(
                            mine: mine,
                            firstCheckin: firstCheckin,
                          ),
                    icon: _busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            isOnWater ? Icons.logout : Icons.sailing,
                            size: 18,
                          ),
                    label: Text(
                      isOnWater
                          ? 'Check Out — Back Ashore'
                          : 'Check In — Going On Water',
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          isOnWater ? Colors.orange.shade700 : Colors.teal,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: () => _openRosterSheet(all),
                  child: const Text('Roster'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }
}

class _WaterRosterSheet extends StatelessWidget {
  const _WaterRosterSheet({
    required this.checkins,
    required this.allowRcOverride,
    required this.onMarkAshore,
  });

  final List<WaterCheckin> checkins;
  final bool allowRcOverride;
  final Future<void> Function(WaterCheckin) onMarkAshore;

  @override
  Widget build(BuildContext context) {
    final onWater = checkins.where((c) => c.isOnWater).toList();
    final offWater = checkins.where((c) => !c.isOnWater).toList();

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      builder: (_, controller) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
            child: Row(
              children: [
                const Icon(Icons.waves, color: Colors.teal),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'On / Off Water Roster (${onWater.length} on water)',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: checkins.isEmpty
                ? const Center(
                    child: Text(
                      'No one has checked in on the water today.',
                      style: TextStyle(color: Colors.grey),
                    ),
                  )
                : ListView(
                    controller: controller,
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (onWater.isNotEmpty) ...[
                        Text(
                          'Currently On Water (${onWater.length})',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.teal.shade800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final c in onWater)
                          _RosterTile(
                            checkin: c,
                            showOverride: allowRcOverride,
                            onMarkAshore: () => onMarkAshore(c),
                          ),
                        const SizedBox(height: 16),
                      ],
                      if (offWater.isNotEmpty) ...[
                        Text(
                          'Safely Back Ashore (${offWater.length})',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Colors.green.shade800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        for (final c in offWater)
                          _RosterTile(checkin: c, showOverride: false),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _RosterTile extends StatelessWidget {
  const _RosterTile({
    required this.checkin,
    required this.showOverride,
    this.onMarkAshore,
  });

  final WaterCheckin checkin;
  final bool showOverride;
  final VoidCallback? onMarkAshore;

  @override
  Widget build(BuildContext context) {
    final boatInfo = [
      if (checkin.boatName.isNotEmpty) checkin.boatName,
      if (checkin.sailNumber.isNotEmpty) '#${checkin.sailNumber}',
    ].join(' ');

    final timeLine = checkin.isOnWater
        ? 'On water since ${DateFormat.jm().format(checkin.checkedInAt.toLocal())}'
        : 'Ashore at ${checkin.checkedOutAt != null ? DateFormat.jm().format(checkin.checkedOutAt!.toLocal()) : '—'}';

    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        dense: true,
        leading: CircleAvatar(
          radius: 16,
          backgroundColor:
              checkin.isOnWater ? Colors.teal : Colors.green.shade600,
          child: Text(
            checkin.roleLabel.substring(0, 1),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ),
        title: Text(
          '${checkin.memberName} (${checkin.roleLabel})',
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
        ),
        subtitle: Text(
          boatInfo.isNotEmpty ? '$boatInfo · $timeLine' : timeLine,
          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
        ),
        trailing: showOverride && checkin.isOnWater
            ? TextButton(
                onPressed: onMarkAshore,
                child: const Text('Mark Ashore'),
              )
            : Icon(
                checkin.isOnWater ? Icons.waves : Icons.check_circle,
                color: checkin.isOnWater ? Colors.teal : Colors.green,
                size: 18,
              ),
      ),
    );
  }
}
