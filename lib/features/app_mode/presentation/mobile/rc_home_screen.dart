import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:mpyc_raceday/shared/widgets/race_map_view.dart';

import '../../../../core/app_config.dart';
import '../../../../core/club_branding_provider.dart';
import '../../../demo/demo_mode_service.dart';
import '../../../rc_race/presentation/rc_live_providers.dart';
import '../../../rc_race/presentation/rc_race_providers.dart';
import '../../../water_checkin/presentation/widgets/water_checkin_card.dart';
import 'rc_session_header.dart';

/// RC-specific home screen — focused on Race Control, Fleet Broadcast, and Live Map.
class RcHomeScreen extends ConsumerStatefulWidget {
  const RcHomeScreen({super.key});

  @override
  ConsumerState<RcHomeScreen> createState() => _RcHomeScreenState();
}

class _RcHomeScreenState extends ConsumerState<RcHomeScreen> {
  Future<void> _resetDemo(String eventId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset Demo Race?'),
        content: const Text(
          'This will clear all check-ins, starts, finishes, and broadcasts for this demo race and reset it to setup.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.orange),
            child: const Text('Reset'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await DemoModeService.resetDemoRace(eventId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Demo race reset to setup')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Reset failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todaysSessionProvider);
    if (today.isLoading || today.hasError) {
      return RcSessionFeedback(failed: today.hasError);
    }
    final session = today.value;
    final eventId = session?.id;
    final hasEvent = eventId != null;

    final (statusLabel, statusColor) = rcStatus(session?.status);

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        // On-water safety check-in / check-out + live roster
        const WaterCheckinCard(role: 'rc', allowRcOverride: true),
        const SizedBox(height: 8),

        // Event header
        if (hasEvent)
          Card(
            color: Color.alphaBlend(
              statusColor.withValues(alpha: 0.08),
              Theme.of(context).colorScheme.surface,
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(Icons.sailing, color: statusColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              session?.name ?? 'Race Day',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              DateFormat.yMMMd().format(DateTime.now()),
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.grey,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          statusLabel,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (!AppConfig.useSupabase && session!.isDemo) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      height: 36,
                      child: OutlinedButton.icon(
                        onPressed: () => _resetDemo(eventId),
                        icon: const Icon(
                          Icons.refresh,
                          size: 16,
                          color: Colors.orange,
                        ),
                        label: const Text(
                          'Reset Demo Race',
                          style: TextStyle(fontSize: 12, color: Colors.orange),
                        ),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: Colors.orange),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          )
        else
          Card(
            color: Colors.grey.shade100,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(Icons.event_busy, size: 32, color: Colors.grey.shade400),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'No race event today',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          DateFormat.yMMMd().format(DateTime.now()),
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!AppConfig.useSupabase)
                    FilledButton.icon(
                      onPressed: () => context.push('/demo'),
                      icon: const Icon(Icons.play_arrow, size: 16),
                      label: const Text('Demo', style: TextStyle(fontSize: 12)),
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.orange,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                      ),
                    ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 12),

        // Run Race — primary action (only with event)
        if (hasEvent) ...[
          Card(
            color: Colors.indigo.shade50,
            child: InkWell(
              onTap: () => context.push('/rc-race/$eventId'),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.indigo.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.flag,
                        color: Colors.indigo,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Run Race',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              color: Colors.indigo.shade800,
                            ),
                          ),
                          const Text(
                            'Setup → Check-In → Start → Score → Review',
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.arrow_forward_ios,
                      color: Colors.indigo,
                      size: 18,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Race Control quick actions — always visible
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.flag, color: Colors.indigo, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Race Control',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (hasEvent) ...[
                      _QuickAction(
                        icon: Icons.how_to_reg,
                        label: 'Check-In',
                        onTap: () => context.push('/checkin/$eventId'),
                      ),
                      _QuickAction(
                        icon: Icons.timer,
                        label: 'Start Sequence',
                        onTap: () => context.push('/timing/start/$eventId'),
                      ),
                      _QuickAction(
                        icon: Icons.sports_score,
                        label: 'Record Finishes',
                        onTap: () => context.push('/timing/$eventId'),
                      ),
                      _QuickAction(
                        icon: Icons.map,
                        label: 'Select Course',
                        onTap: () => context.push('/courses/select/$eventId'),
                      ),
                      _QuickAction(
                        icon: Icons.report,
                        label: 'Incident',
                        onTap: () => context.push('/incidents/report/$eventId'),
                      ),
                      _QuickAction(
                        icon: Icons.campaign,
                        label: 'Broadcast',
                        onTap: () =>
                            context.push('/courses/broadcast/$eventId'),
                      ),
                    ],
                    _QuickAction(
                      icon: Icons.history,
                      label: 'Race History',
                      onTap: () => context.push('/rc-race-history'),
                    ),
                    _QuickAction(
                      icon: Icons.checklist,
                      label: 'Checklists',
                      onTap: () => context.push('/checklists'),
                    ),
                    _QuickAction(
                      icon: Icons.build,
                      label: 'Maintenance',
                      onTap: () => context.push('/maintenance/feed'),
                    ),
                    if (!AppConfig.useSupabase)
                      _QuickAction(
                        icon: Icons.play_circle,
                        label: 'Demo Race',
                        onTap: () => context.push('/demo'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Fleet Broadcast (only with event)
        if (hasEvent) ...[
          Card(
            color: Colors.red.shade50,
            child: InkWell(
              onTap: () => context.push('/courses/broadcast/$eventId'),
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.campaign,
                        color: Colors.red,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Fleet Broadcast',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: Colors.red.shade800,
                            ),
                          ),
                          const Text(
                            'Send messages to all racers, skippers, or onshore',
                            style: TextStyle(fontSize: 12, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: Colors.red),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Live Race Map (expandable to fullscreen)
          _RcLiveMapCard(eventId: eventId),
          const SizedBox(height: 16),
        ],
      ],
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.indigo.shade50,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.indigo.shade100),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: Colors.indigo),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Live Race Map card with fullscreen toggle
// ═══════════════════════════════════════════════════════════════════

class _RcLiveMapCard extends StatelessWidget {
  const _RcLiveMapCard({required this.eventId});
  final String eventId;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            child: Row(
              children: [
                const Icon(Icons.map, color: Colors.blue, size: 20),
                const SizedBox(width: 6),
                const Text(
                  'Live Race Map',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const Spacer(),
                _LiveBoatCount(eventId),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.fullscreen, size: 22),
                  tooltip: 'Fullscreen',
                  onPressed: () => _openFullscreen(context),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
          ),
          SizedBox(height: 300, child: _FleetMap(eventId)),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                _LegendDot(color: Colors.blue, label: 'Boats'),
                const SizedBox(width: 12),
                _LegendDot(color: Colors.red, label: 'RC'),
                const SizedBox(width: 12),
                _LegendDot(color: Colors.orange, label: 'Marks'),
                const SizedBox(width: 12),
                _LegendDot(color: Colors.grey, label: 'Stale'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _openFullscreen(BuildContext context) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => _FullscreenMapPage(eventId)));
  }
}

class _LiveBoatCount extends ConsumerWidget {
  const _LiveBoatCount(this.eventId);
  final String eventId;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final positions = ref.watch(rcLivePositionsProvider(eventId));
    if (positions.hasError || positions.isLoading) {
      return const SizedBox.shrink();
    }
    final count = positions.requireValue.length;
    if (count == 0) {
      return Text(
        'No boats',
        style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$count live',
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.bold,
          color: Colors.blue,
        ),
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 3),
        Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// Fullscreen Live Map
// ═══════════════════════════════════════════════════════════════════

class _FullscreenMapPage extends StatelessWidget {
  const _FullscreenMapPage(this.eventId);
  final String eventId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Live Race Map'),
        actions: [_LiveBoatCount(eventId), const SizedBox(width: 12)],
      ),
      body: _FleetMap(eventId, fullscreen: true),
    );
  }
}

class _FleetMap extends ConsumerWidget {
  const _FleetMap(this.eventId, {this.fullscreen = false});
  final String eventId;
  final bool fullscreen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final positions = ref.watch(rcLivePositionsProvider(eventId));
    final marks = ref.watch(rcMarksProvider);
    if (positions.hasError) {
      return Center(
        child: TextButton(
          onPressed: () => ref.invalidate(rcLivePositionsProvider(eventId)),
          child: const Text('Retry live positions'),
        ),
      );
    }
    if (positions.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final pins = <RaceMapPin>[];
    var boatIndex = 0;
    for (final position in positions.requireValue) {
      final sail = position.sailNumber;
      final boat = position.boatName;
      final speed = position.speedKts;
      final updatedAt = position.updatedAt;
      final age = updatedAt != null
          ? DateTime.now().difference(updatedAt)
          : const Duration(hours: 1);
      final isStale = age.inSeconds > 60;
      final source = position.source;
      final color = source == 'rc'
          ? Colors.red
          : isStale
          ? Colors.grey
          : Colors.blue;
      final label = sail.isNotEmpty ? sail : boat;
      final pos = LatLng(position.lat, position.lon);

      pins.add(
        RaceMapPin(
          id: 'rc_boat_${boatIndex++}_$label',
          position: pos,
          label: label.isEmpty ? 'Boat' : label,
          shortLabel: label.isEmpty ? 'Boat' : label,
          subtitle: '${speed.toStringAsFixed(1)} kn',
          color: color,
          kind: source == 'rc' ? RaceMapPinKind.rcBoat : RaceMapPinKind.boat,
          heading: position.heading,
          isStale: isStale,
          webMarker: Marker(
            point: pos,
            width: 90,
            height: 50,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: isStale
                        ? null
                        : [
                            BoxShadow(
                              color: color.withValues(alpha: 0.4),
                              blurRadius: 6,
                            ),
                          ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.sailing, color: Colors.white, size: 13),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  '${speed.toStringAsFixed(1)} kn',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    color: isStale ? Colors.grey : Colors.black87,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    var markIndex = 0;
    for (final mark in marks.value ?? const <RcMapMark>[]) {
      final name = mark.name;
      final pos = LatLng(mark.lat, mark.lon);
      pins.add(
        RaceMapPin(
          id: 'rc_mark_${markIndex++}_$name',
          position: pos,
          label: 'Mark $name',
          shortLabel: name,
          color: Colors.orange,
          kind: RaceMapPinKind.mark,
          webMarker: Marker(
            point: pos,
            width: 50,
            height: 50,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.location_on, color: Colors.orange, size: 24),
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Stack(
      children: [
        RaceMapView(
          initialCenter: ref.watch(clubMapConfigProvider).center,
          initialZoom: fullscreen ? 14 : 13.5,
          pins: pins,
        ),
        if (marks.hasError || pins.isEmpty)
          Center(
            child: IgnorePointer(
              child: ColoredBox(
                color: Colors.black54,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    marks.hasError
                        ? 'Course marks unavailable'
                        : 'Waiting for boats to transmit positions',
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
