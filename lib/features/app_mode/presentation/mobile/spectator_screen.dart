import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:mpyc_raceday/core/club_branding_provider.dart';
import 'package:mpyc_raceday/core/race_day_providers.dart';
import 'package:mpyc_raceday/features/app_mode/application/mode_access.dart';
import 'package:mpyc_raceday/features/courses/data/models/course_config.dart'
    show courseLabel;
import 'package:mpyc_raceday/features/race_mode/presentation/race_replay_viewer.dart';
import 'package:mpyc_raceday/features/rc_race/presentation/rc_live_providers.dart';
import 'package:mpyc_raceday/shared/widgets/race_map_view.dart';
import 'package:raceday_domain/data.dart' as d;

import '../../../weather/data/models/live_weather.dart';
import '../../../weather/presentation/live_weather_providers.dart';

// ─────────────────────────────────────────────────────────────────
// Spectator Mode — read-only home: Weather · Next Event ·
// Live Leaderboard · Live Race Map
// ─────────────────────────────────────────────────────────────────

class SpectatorScreen extends ConsumerStatefulWidget {
  const SpectatorScreen({super.key});

  @override
  ConsumerState<SpectatorScreen> createState() => _SpectatorScreenState();
}

class _SpectatorScreenState extends ConsumerState<SpectatorScreen> {
  final _mapController = RaceMapController();

  @override
  void dispose() {
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        // 1) Weather Card
        const _WeatherCard(),
        const SizedBox(height: 10),

        // 2) Next Event Card
        const _NextEventCard(),
        const SizedBox(height: 10),

        // 3) Race Status + Live Leaderboard
        const _LeaderboardCard(),
        const SizedBox(height: 10),

        // 4) Live Race Map
        _LiveMapCard(mapController: _mapController),
        const SizedBox(height: 16),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 1) WEATHER CARD
// ═══════════════════════════════════════════════════════════════════

class _WeatherCard extends ConsumerWidget {
  const _WeatherCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final weatherAsync = ref.watch(liveWeatherProvider);

    return weatherAsync.when(
      loading: () => _cardShell(
        icon: Icons.cloud,
        title: 'Weather',
        child: const Padding(
          padding: EdgeInsets.all(20),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      ),
      error: (error, stackTrace) => _emptyWeather(),
      data: (weather) {
        if (weather == null) return _emptyWeather();
        return _weatherContent(context, weather);
      },
    );
  }

  Widget _emptyWeather() {
    return _cardShell(
      icon: Icons.cloud_off,
      title: 'Weather',
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(Icons.cloud_off, size: 40, color: Colors.grey.shade300),
            const SizedBox(height: 8),
            const Text('Weather feed unavailable',
                style: TextStyle(color: Colors.grey)),
          ],
        ),
      ),
    );
  }

  Widget _weatherContent(BuildContext context, LiveWeather w) {
    final age = w.staleness;
    final ageLabel = age.inMinutes < 1
        ? 'Just now'
        : age.inMinutes < 60
            ? '${age.inMinutes}m ago'
            : '${age.inHours}h ago';
    final isStale = w.isStale;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/live-wind'),
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Icon(Icons.air,
                      color: isStale ? Colors.orange : Colors.blue, size: 20),
                  const SizedBox(width: 6),
                  const Text('Weather',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  const Spacer(),
                  if (isStale)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.orange.shade50,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.warning_amber,
                              size: 12, color: Colors.orange),
                          const SizedBox(width: 3),
                          Text('Stale',
                              style: TextStyle(
                                  fontSize: 10,
                                  color: Colors.orange.shade800,
                                  fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  const SizedBox(width: 6),
                  const Icon(Icons.chevron_right,
                      size: 16, color: Colors.grey),
                ],
              ),
              const SizedBox(height: 10),

              // Wind hero
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // Direction arrow
                  Transform.rotate(
                    angle: (w.dirDeg + 180) * 3.14159 / 180,
                    child: Icon(Icons.navigation,
                        size: 32,
                        color: isStale ? Colors.grey : Colors.blue),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            w.speedKts.toStringAsFixed(0),
                            style: const TextStyle(
                                fontSize: 36, fontWeight: FontWeight.w900),
                          ),
                          const SizedBox(width: 3),
                          const Text('kts',
                              style: TextStyle(
                                  fontSize: 14, color: Colors.grey)),
                        ],
                      ),
                      Text(
                        '${w.dirDeg}° ${w.windDirectionLabel}',
                        style: TextStyle(
                            fontSize: 13, color: Colors.grey.shade700),
                      ),
                    ],
                  ),
                  const Spacer(),
                  // Gust + temp column
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      if (w.gustKts != null && w.gustKts! > 0)
                        Text(
                          'Gust ${w.gustKts!.toStringAsFixed(0)} kts',
                          style: TextStyle(
                              fontSize: 12,
                              color: Colors.red.shade400,
                              fontWeight: FontWeight.w600),
                        ),
                      if (w.tempF != null)
                        Text('${w.tempF!.toStringAsFixed(0)}°F',
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w500)),
                      if (w.humidity != null)
                        Text('${w.humidity!.toStringAsFixed(0)}% humidity',
                            style: const TextStyle(
                                fontSize: 11, color: Colors.grey)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Footer: station + freshness
              Row(
                children: [
                  Icon(Icons.cell_tower,
                      size: 12, color: Colors.grey.shade400),
                  const SizedBox(width: 4),
                  Text(w.station.name,
                      style: TextStyle(
                          fontSize: 11, color: Colors.grey.shade500)),
                  const Spacer(),
                  Icon(Icons.access_time,
                      size: 12, color: Colors.grey.shade400),
                  const SizedBox(width: 3),
                  Text(ageLabel,
                      style: TextStyle(
                          fontSize: 11,
                          color: isStale
                              ? Colors.orange
                              : Colors.grey.shade500)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _cardShell(
      {required IconData icon,
      required String title,
      required Widget child}) {
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            child: Row(
              children: [
                Icon(icon, size: 18, color: Colors.blue),
                const SizedBox(width: 6),
                Text(title,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold, fontSize: 14)),
              ],
            ),
          ),
          child,
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 2) NEXT EVENT CARD
// ═══════════════════════════════════════════════════════════════════

class _NextEventCard extends ConsumerWidget {
  const _NextEventCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final event = ref.watch(nextEventProvider).value;

    return Builder(
      builder: (context) {
        if (event == null) {
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Icon(Icons.event_busy,
                      size: 40, color: Colors.grey.shade300),
                  const SizedBox(height: 8),
                  const Text('No events scheduled',
                      style: TextStyle(color: Colors.grey, fontSize: 14)),
                ],
              ),
            ),
          );
        }

        final name = event.name.isEmpty ? 'Race Day' : event.name;
        final date = event.eventDate;
        final status = event.sessionStatus.wire;
        final courseName = event.courseId == null
            ? null
            : ref.watch(courseNameProvider(event.courseId!)).value;
        const String? courseNumber = null;
        final startTime = event.startedAt;
        final isToday = date.year == now.year &&
            date.month == now.month &&
            date.day == now.day;

        // Map status to display
        final (statusLabel, statusColor, statusIcon) = switch (status) {
          'setup' => ('Setting Up', Colors.orange, Icons.settings),
          'checkin_open' => ('Check-In Open', Colors.teal, Icons.how_to_reg),
          'start_pending' => ('Start Pending', Colors.amber, Icons.timer),
          'running' => ('RACING', Colors.green, Icons.sailing),
          'scoring' => ('Scoring', Colors.blue, Icons.sports_score),
          'review' => ('Review', Colors.purple, Icons.rate_review),
          'finalized' => ('Complete', Colors.indigo, Icons.check_circle),
          'abandoned' => ('Abandoned', Colors.red, Icons.cancel),
          _ => ('Upcoming', Colors.blue, Icons.event),
        };

        return Card(
          color: Color.alphaBlend(
            statusColor.withValues(alpha: 0.08),
            Theme.of(context).colorScheme.surface,
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(statusIcon, color: statusColor, size: 20),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(name,
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: statusColor,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(statusLabel,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Icon(Icons.calendar_today,
                        size: 14, color: Colors.grey.shade500),
                    const SizedBox(width: 4),
                    Text(
                      isToday
                          ? 'Today'
                          : DateFormat.MMMEd().format(date),
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight:
                              isToday ? FontWeight.bold : FontWeight.normal,
                          color: isToday
                              ? Colors.green.shade700
                              : Colors.grey.shade700),
                    ),
                    if (startTime != null) ...[
                      const SizedBox(width: 12),
                      Icon(Icons.access_time,
                          size: 14, color: Colors.grey.shade500),
                      const SizedBox(width: 4),
                      Text('Started ${DateFormat.jm().format(startTime)}',
                          style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey.shade700)),
                    ],
                  ],
                ),
                if (courseName != null) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.map,
                          size: 14, color: Colors.grey.shade500),
                      const SizedBox(width: 4),
                      Text(
                        courseLabel(courseNumber, courseName),
                        style: TextStyle(
                            fontSize: 13, color: Colors.grey.shade700),
                      ),
                    ],
                  ),
                ],
                // Race elapsed clock when running
                if (status == 'running' && startTime != null) ...[
                  const SizedBox(height: 8),
                  _RaceElapsedBanner(startTime: startTime),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RaceElapsedBanner extends StatelessWidget {
  const _RaceElapsedBanner({required this.startTime});
  final DateTime startTime;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder(
      stream: Stream.periodic(const Duration(seconds: 1)),
      builder: (context, _) {
        final elapsed = DateTime.now().difference(startTime);
        final h = elapsed.inHours;
        final m = elapsed.inMinutes % 60;
        final s = elapsed.inSeconds % 60;
        final label = h > 0
            ? '${h}h ${m.toString().padLeft(2, '0')}m'
            : '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
          decoration: BoxDecoration(
            color: Colors.green.shade700,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.timer, color: Colors.white, size: 16),
              const SizedBox(width: 6),
              Text('Race Time: $label',
                  style: const TextStyle(
                      color: Colors.white,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 15)),
            ],
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 3) LIVE LEADERBOARD CARD
// ═══════════════════════════════════════════════════════════════════

class _LeaderboardCard extends ConsumerWidget {
  const _LeaderboardCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final event = ref.watch(todaysEventProvider).value;
    return Builder(
      builder: (context) {
        if (event == null) {
          return _noRaceCard();
        }

        final raceStartId = event.raceStartId;
        final status = event.sessionStatus.wire;
        final isActive = ['running', 'scoring'].contains(status);
        final isComplete =
            ['review', 'finalized'].contains(status);

        if (raceStartId == null || raceStartId.isEmpty) {
          if (isActive) {
            return _inProgressNoFinishes(context);
          }
          return _noRaceCard();
        }

        // Stream finish records for this race
        final finishDocs = [
          ...?ref.watch(finishesForStartProvider(raceStartId)).value,
        ]..sort((a, b) => (a.position ?? 999).compareTo(b.position ?? 999));
        return Builder(
          builder: (context) {
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      children: [
                        Icon(Icons.leaderboard,
                            color: isActive
                                ? Colors.green
                                : Colors.amber,
                            size: 20),
                        const SizedBox(width: 6),
                        Text(
                          isActive
                              ? 'Live Leaderboard'
                              : isComplete
                                  ? 'Race Results'
                                  : 'Leaderboard',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                        const Spacer(),
                        if (isActive)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.green,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Text('LIVE',
                                    style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        TextButton(
                          onPressed: () =>
                              context.push('/leaderboard'),
                          child: const Text('Full Results',
                              style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),

                    if (finishDocs.isEmpty) ...[
                      const SizedBox(height: 12),
                      Center(
                        child: Column(
                          children: [
                            Icon(Icons.hourglass_empty,
                                size: 32,
                                color: Colors.grey.shade300),
                            const SizedBox(height: 6),
                            Text(
                              isActive
                                  ? 'Finish order will appear as boats finish'
                                  : 'No results available',
                              style: const TextStyle(
                                  color: Colors.grey, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                    ] else ...[
                      const SizedBox(height: 6),
                      // Results header
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Row(
                          children: [
                            SizedBox(
                                width: 30,
                                child: Text('#',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11,
                                        color: Colors.grey))),
                            Expanded(
                                child: Text('Boat',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11,
                                        color: Colors.grey))),
                            SizedBox(
                                width: 60,
                                child: Text('Time',
                                    style: TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 11,
                                        color: Colors.grey))),
                            SizedBox(
                                width: 40,
                                child: Text('',
                                    style: TextStyle(fontSize: 11))),
                          ],
                        ),
                      ),
                      // Show top 8 finishes
                      ...finishDocs.take(8).map((doc) {
                        final pos = doc.position ?? 0;
                        final sail = doc.sailNumber;
                        final boat = doc.boatName;
                        final elapsed = doc.elapsedSeconds ?? 0;
                        final letterScore = doc.code.name;
                        final isFinished =
                            letterScore == 'finished';
                        final dur =
                            Duration(seconds: elapsed.toInt());
                        final timeStr = isFinished
                            ? '${dur.inMinutes}:${(dur.inSeconds % 60).toString().padLeft(2, '0')}'
                            : letterScore.toUpperCase();

                        return Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 7),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                  color: Colors.grey.shade100),
                            ),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 30,
                                child: Text(
                                  isFinished ? '$pos' : '—',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    color: pos <= 3 && isFinished
                                        ? Colors.amber.shade800
                                        : Colors.black87,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Text(sail,
                                        style: const TextStyle(
                                            fontWeight:
                                                FontWeight.bold,
                                            fontSize: 13)),
                                    if (boat.isNotEmpty)
                                      Text(boat,
                                          style: TextStyle(
                                              fontSize: 11,
                                              color: Colors
                                                  .grey.shade600)),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 60,
                                child: Text(timeStr,
                                    style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 12,
                                        color: isFinished
                                            ? Colors.black87
                                            : Colors.orange)),
                              ),
                              SizedBox(
                                width: 40,
                                child: pos <= 3 && isFinished
                                    ? Icon(
                                        Icons.emoji_events,
                                        size: 16,
                                        color: pos == 1
                                            ? Colors.amber
                                            : pos == 2
                                                ? Colors.grey
                                                : Colors
                                                    .brown.shade300,
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ],
                          ),
                        );
                      }),
                      if (finishDocs.length > 8)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Center(
                            child: Text(
                              '+ ${finishDocs.length - 8} more',
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.grey),
                            ),
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _noRaceCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Icon(Icons.sailing, size: 40, color: Colors.grey.shade300),
            const SizedBox(height: 8),
            const Text('No active race',
                style: TextStyle(color: Colors.grey, fontSize: 14)),
            const SizedBox(height: 4),
            const Text('Results will appear when a race is in progress.',
                style: TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _inProgressNoFinishes(BuildContext context) {
    return Card(
      color: Color.alphaBlend(
        Colors.green.withValues(alpha: 0.08),
        Theme.of(context).colorScheme.surface,
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const Icon(Icons.sailing, size: 40, color: Colors.green),
            const SizedBox(height: 8),
            const Text('Race In Progress',
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Colors.green)),
            const SizedBox(height: 4),
            Text('Finish order will appear as boats cross the line.',
                style: TextStyle(
                    color: Colors.grey.shade600, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 4b) DELAYED RACE MAP (race viewer)
// ═══════════════════════════════════════════════════════════════════

class _DelayedMapCard extends StatelessWidget {
  const _DelayedMapCard({required this.eventId});
  final String? eventId;

  @override
  Widget build(BuildContext context) {
    final id = eventId;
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
                  'Race Map',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                ),
                const Spacer(),
                Text(
                  '${viewerDelay.inMinutes} min delay',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 300,
            child: id == null
                ? const Center(child: Text('No race today'))
                : RaceReplayViewer(
                    eventId: id,
                    embedded: true,
                    delayDuration: viewerDelay,
                  ),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 4) LIVE RACE MAP CARD
// ═══════════════════════════════════════════════════════════════════

class _LiveMapCard extends ConsumerWidget {
  const _LiveMapCard({required this.mapController});
  final RaceMapController mapController;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The race viewer shows positions with a delay; only race committee on
    // duty, RC chairs and admins see them in real time.
    final races = ref.watch(todaysRacesProvider).value ?? const [];
    final eventId = races.firstOrNull?.eventId;
    if (!ref.watch(seesRealTimePositionsProvider)) {
      return _DelayedMapCard(eventId: eventId);
    }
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
                const Text('Live Race Map',
                    style:
                        TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                const Spacer(),
                // Live boat count badge
                _LiveBoatCount(eventId: eventId),
              ],
            ),
          ),
          SizedBox(
            height: 300,
            child: _buildMap(ref, eventId),
          ),
          // Legend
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
                _LegendDot(color: Colors.grey, label: 'Stale (>60s)'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMap(WidgetRef ref, String? eventId) {
    final pins = <RaceMapPin>[];
    final live = eventId == null
        ? const <RcBoatPosition>[]
        : (ref.watch(rcLivePositionsProvider(eventId)).value ?? const [])
              .where(_isFreshLivePosition)
              .toList();

    // Layer 1: live positions
    var boatIndex = 0;
    for (final d in live) {
      final sail = d.sailNumber;
      final boat = d.boatName;
      final speed = d.speedKts;
      final updatedAt = d.updatedAt;
      final age = updatedAt != null
          ? DateTime.now().difference(updatedAt)
          : const Duration(hours: 1);
      final isStale = age.inSeconds > 60;
      final color = d.source == 'rc'
          ? Colors.red
          : isStale
          ? Colors.grey
          : Colors.blue;
      final label = sail.isNotEmpty ? sail : boat;
      final pos = LatLng(d.lat, d.lon);
      pins.add(
        RaceMapPin(
          id: 'boat_${boatIndex++}_${d.sailNumber}_${d.boatName}',
          position: pos,
          label: label.isEmpty ? 'Boat' : label,
          shortLabel: label.isEmpty ? 'Boat' : label,
          subtitle: '${speed.toStringAsFixed(1)} kn',
          color: color,
          kind: d.source == 'rc' ? RaceMapPinKind.rcBoat : RaceMapPinKind.boat,
          heading: d.heading,
          isStale: isStale,
          webMarker: Marker(
            point: pos,
            width: 80,
            height: 46,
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
                    boxShadow: isStale
                        ? null
                        : [
                            BoxShadow(
                              color: color.withValues(alpha: 0.4),
                              blurRadius: 5,
                            ),
                          ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.sailing, color: Colors.white, size: 11),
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
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${speed.toStringAsFixed(1)} kn',
                      style: TextStyle(
                        fontSize: 8,
                        fontWeight: FontWeight.bold,
                        color: isStale ? Colors.grey : Colors.black87,
                      ),
                    ),
                    if (isStale) ...[
                      const SizedBox(width: 3),
                      Text(
                        '${age.inMinutes}m',
                        style: const TextStyle(
                          fontSize: 8,
                          color: Colors.orange,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Layer 2: course marks
    final marks = ref.watch(rcMarksProvider).value ?? const <RcMapMark>[];
    var markIndex = 0;
    for (final m in marks) {
      final pos = LatLng(m.lat, m.lon);
      pins.add(
        RaceMapPin(
          id: 'mark_${markIndex++}_${m.name}',
          position: pos,
          label: 'Mark ${m.name}',
          shortLabel: m.name,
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
                  m.name,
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

    // Layer 3: track trails
    final tracks = eventId == null
        ? const <String, List<d.TrackPoint>>{}
        : ref.watch(rcTracksProvider(eventId)).value ?? const {};
    final lines = <RaceMapLine>[];
    var i = 0;
    for (final entry in tracks.entries) {
      final t = entry.value;
      if (t.length >= 2) {
        lines.add(
          RaceMapLine(
            id: 'track_${entry.key}',
            points: [for (final p in t) LatLng(p.lat, p.lon)],
            color: _boatColors[i % _boatColors.length].withValues(alpha: 0.7),
            width: 2.5,
          ),
        );
      }
      i++;
    }

    final map = RaceMapView(
      controller: mapController,
      initialCenter: ref.watch(clubMapConfigProvider).center,
      initialZoom: 13.5,
      pins: pins,
      lines: lines,
    );

    if (live.isEmpty && marks.isEmpty) {
      return Stack(
        children: [
          map,
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Waiting for boats to transmit positions',
                style: TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          ),
        ],
      );
    }
    return map;
  }

  static const _boatColors = [
    Colors.blue,
    Colors.red,
    Colors.green,
    Colors.orange,
    Colors.purple,
    Colors.teal,
    Colors.pink,
    Colors.amber,
  ];
}

/// Live positions are never cleaned up when a boat stops transmitting, so
/// only count ones updated recently.
bool _isFreshLivePosition(RcBoatPosition p) {
  final updatedAt = p.updatedAt;
  if (updatedAt == null) return false;
  return DateTime.now().difference(updatedAt) < const Duration(minutes: 10);
}

class _LiveBoatCount extends ConsumerWidget {
  const _LiveBoatCount({required this.eventId});
  final String? eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = eventId;
    final live = id == null
        ? const <RcBoatPosition>[]
        : ref.watch(rcLivePositionsProvider(id)).value ?? const [];
    return Builder(
      builder: (context) {
        final count = live.where(_isFreshLivePosition).length;
        if (count == 0) {
          return Text('No boats transmitting',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500));
        }
        return Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: Colors.blue.shade50,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.sailing, size: 12, color: Colors.blue),
              const SizedBox(width: 4),
              Text('$count live',
                  style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue)),
            ],
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// SHARED WIDGETS
// ═══════════════════════════════════════════════════════════════════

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
