import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:mpyc_raceday/core/club_branding_provider.dart';
import 'package:mpyc_raceday/shared/widgets/race_map_view.dart';

import '../../../application/race_control.dart';
import '../../../data/models/race_session.dart';
import '../../rc_live_providers.dart';
import '../../rc_race_providers.dart';

/// Step 4: Race running — live map with checked-in boat positions.
class RcRunningStep extends ConsumerStatefulWidget {
  const RcRunningStep({super.key, required this.session});

  final RaceSession session;

  @override
  ConsumerState<RcRunningStep> createState() => _RcRunningStepState();
}

class _RcRunningStepState extends ConsumerState<RcRunningStep> {
  final _mapController = RaceMapController();

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Race clock
        if (widget.session.startTime != null)
          _RaceClock(startTime: widget.session.startTime!),

        // Live map
        Expanded(
          child: Stack(
            children: [
              _buildLiveMap(),
              // Boat count overlay
              Positioned(
                top: 8,
                right: 8,
                child: _BoatCountBadge(eventId: widget.session.id),
              ),
            ],
          ),
        ),

        // Action buttons
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              // Abandon button
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton.icon(
                    onPressed: () => _confirmAbandon(context),
                    icon: const Icon(Icons.cancel, color: Colors.red, size: 16),
                    label: const Text(
                      'Abandon',
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.red, fontSize: 13),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Colors.red),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Move to scoring
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: _moveToScoring,
                    icon: const Icon(Icons.sports_score, size: 18),
                    label: const Text(
                      'Begin Scoring',
                      style: TextStyle(fontSize: 14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLiveMap() {
    final live =
        ref.watch(rcLivePositionsProvider(widget.session.id)).value ??
        const <RcBoatPosition>[];
    final marks = ref.watch(rcMarksProvider).value ?? const <RcMapMark>[];
    final pins = <RaceMapPin>[];

    var boatIndex = 0;
    for (final p in live) {
      final lat = p.lat;
      final lon = p.lon;
      final sail = p.sailNumber;
      final boat = p.boatName;
      final speed = p.speedKts;
      final updatedAt = p.updatedAt;
      final age = updatedAt != null
          ? DateTime.now().difference(updatedAt)
          : const Duration(hours: 1);
      final isStale = age.inSeconds > 60;
      final source = p.source;
      final color = source == 'rc'
          ? Colors.red
          : isStale
          ? Colors.grey
          : Colors.blue;
      final label = sail.isNotEmpty ? sail : boat;
      final pos = LatLng(lat, lon);

      pins.add(
        RaceMapPin(
          id: 'run_boat_${boatIndex++}_$label',
          position: pos,
          label: label.isEmpty ? 'Boat' : label,
          shortLabel: label.isEmpty ? 'Boat' : label,
          subtitle: '${speed.toStringAsFixed(1)} kn',
          color: color,
          kind: source == 'rc' ? RaceMapPinKind.rcBoat : RaceMapPinKind.boat,
          heading: p.heading,
          isStale: isStale,
          webMarker: Marker(
            point: pos,
            width: 80,
            height: 44,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: [
                      BoxShadow(
                        color: color.withValues(alpha: 0.4),
                        blurRadius: 4,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.sailing, color: Colors.white, size: 12),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          label,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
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
                    fontSize: 8,
                    color: isStale ? Colors.grey : Colors.black87,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Add course marks
    var markIndex = 0;
    for (final m in marks) {
      final pos = LatLng(m.lat, m.lon);
      final name = m.name;
      pins.add(
        RaceMapPin(
          id: 'run_mark_${markIndex++}_$name',
          position: pos,
          label: 'Mark $name',
          shortLabel: name,
          color: Colors.orange,
          kind: RaceMapPinKind.mark,
          webMarker: Marker(
            point: pos,
            width: 40,
            height: 40,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.location_on, color: Colors.orange, size: 20),
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: 8,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return RaceMapView(
      controller: _mapController,
      initialCenter: ref.watch(clubMapConfigProvider).center,
      initialZoom: 13.5,
      pins: pins,
    );
  }

  Future<void> _confirmAbandon(BuildContext context) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final controller = TextEditingController();
        return AlertDialog(
          title: const Text('Abandon Race?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'This will end the race and mark it as abandoned. '
                'No further finishes will be recorded.',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  labelText: 'Reason (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, controller.text.trim()),
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('ABANDON RACE'),
            ),
          ],
        );
      },
    );
    if (reason != null) {
      // Cancels the race for every mode: no finishes, demo fleet stopped,
      // race start marked abandoned and the fleet told (push included).
      await ref
          .read(raceControlProvider)
          .abandon(
            widget.session.id,
            reason: reason,
            raceStartId: widget.session.raceStartId,
          );
    }
  }

  Future<void> _moveToScoring() async {
    await ref.read(rcRaceRepositoryProvider).moveToScoring(widget.session.id);
  }
}

class _RaceClock extends StatelessWidget {
  const _RaceClock({required this.startTime});

  final DateTime startTime;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: Stream.periodic(const Duration(seconds: 1)),
      builder: (context, _) {
        final elapsed = DateTime.now().difference(startTime);
        final m = elapsed.inMinutes;
        final s = elapsed.inSeconds % 60;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 8),
          color: Colors.black,
          child: Text(
            '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.green,
              fontSize: 40,
              fontWeight: FontWeight.bold,
              fontFamily: 'monospace',
            ),
          ),
        );
      },
    );
  }
}

class _BoatCountBadge extends ConsumerWidget {
  const _BoatCountBadge({required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Builder(
      builder: (context) {
        final count =
            ref.watch(rcLivePositionsProvider(eventId)).value?.length ?? 0;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.black87,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.sailing, color: Colors.white, size: 14),
              const SizedBox(width: 4),
              Text(
                '$count live',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
