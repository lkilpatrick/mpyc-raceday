import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:mpyc_raceday/core/backend_providers.dart';
import 'package:mpyc_raceday/core/club_branding_provider.dart';
import 'package:mpyc_raceday/shared/widgets/race_map_view.dart';
import 'package:raceday_domain/data.dart' as d;

import '../data/models/race_track.dart';

/// Race Replay Viewer — plays back GPS tracks from a completed race.
/// Works on both mobile and web. Shows all boats' tracks with a time
/// scrubber to replay the race.
class RaceReplayViewer extends ConsumerStatefulWidget {
  const RaceReplayViewer({
    super.key,
    required this.eventId,
    this.eventName = 'Race Replay',
    this.embedded = false,
    this.delayDuration,
  });

  final String eventId;
  final String eventName;
  final bool embedded;

  /// If set, shows a delayed live view instead of a replay.
  final Duration? delayDuration;

  @override
  ConsumerState<RaceReplayViewer> createState() => _RaceReplayViewerState();
}

class _RaceReplayViewerState extends ConsumerState<RaceReplayViewer> {
  final _mapController = RaceMapController();
  d.TrackingRepository get _tracking => ref.read(trackingRepositoryProvider);

  static TrackPoint _toApp(d.TrackPoint p) => TrackPoint(
    lat: p.lat,
    lon: p.lon,
    timestamp: p.recordedAt,
    speedKnots: p.speedKts,
    heading: p.heading,
    accuracy: p.accuracyM,
  );

  // All boat tracks
  final List<_ReplayBoat> _boats = [];
  bool _loading = true;
  String? _error;

  // Replay state
  DateTime? _raceStart;
  Duration _totalDuration = Duration.zero;
  double _playbackPosition = 0; // 0.0 to 1.0
  bool _playing = false;
  Timer? _playTimer;
  double _playbackSpeed = 1.0;

  // Delayed live mode
  Timer? _delayedPollTimer;

  static const _boatColors = [
    Colors.blue,
    Colors.red,
    Colors.green,
    Colors.orange,
    Colors.purple,
    Colors.teal,
    Colors.pink,
    Colors.amber,
    Colors.cyan,
    Colors.lime,
  ];

  @override
  void initState() {
    super.initState();
    if (widget.delayDuration != null) {
      _startDelayedLiveMode();
    } else {
      _loadTracks();
    }
  }

  @override
  void dispose() {
    _playTimer?.cancel();
    _delayedPollTimer?.cancel();
    super.dispose();
  }

  // ── Replay Mode ──

  Future<void> _loadTracks() async {
    try {
      final summaries = await _tracking.getTracks(widget.eventId);
      if (!mounted) return;
      if (summaries.isEmpty) {
        setState(() {
          _loading = false;
          _error = 'No track data found for this race';
        });
        return;
      }
      DateTime? earliest;
      DateTime? latest;
      for (var i = 0; i < summaries.length; i++) {
        final t = summaries[i];
        final points = (await _tracking.getTrack(
          widget.eventId,
          t.boatKey,
        )).map(_toApp).toList();
        if (points.isEmpty) continue;
        _boats.add(
          _ReplayBoat(
            key: t.boatKey,
            sailNumber: t.sailNumber ?? '',
            boatName: t.boatName ?? '',
            color: _boatColors[i % _boatColors.length],
            points: points,
          ),
        );
        final first = points.first.timestamp;
        final last = points.last.timestamp;
        if (earliest == null || first.isBefore(earliest)) earliest = first;
        if (latest == null || last.isAfter(latest)) latest = last;
      }
      _finalizeLoad(earliest, latest);
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Error loading tracks: $e';
        });
      }
    }
  }

  void _finalizeLoad(DateTime? earliest, DateTime? latest) {
    if (!mounted) return;
    if (_boats.isEmpty || earliest == null) {
      setState(() {
        _loading = false;
        _error = 'No track data found';
      });
      return;
    }

    setState(() {
      _raceStart = earliest;
      _totalDuration = latest!.difference(earliest);
      _loading = false;
    });
  }

  Duration get _elapsed => _totalDuration * _playbackPosition;

  void _stepPlayback(int seconds) {
    final total = _totalDuration.inMilliseconds;
    if (total == 0) return;
    final target = (_elapsed + Duration(seconds: seconds)).inMilliseconds;
    _playTimer?.cancel();
    setState(() {
      _playing = false;
      _playbackPosition = target.clamp(0, total) / total;
    });
  }

  void _togglePlayback() {
    if (_totalDuration == Duration.zero) return;
    if (_playing) {
      _playTimer?.cancel();
      setState(() => _playing = false);
    } else {
      if (_playbackPosition >= 1.0) {
        setState(() => _playbackPosition = 0);
      }
      setState(() => _playing = true);
      _playTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
        if (!mounted) return;
        final increment = (50 * _playbackSpeed) / _totalDuration.inMilliseconds;
        setState(() {
          _playbackPosition += increment;
          if (_playbackPosition >= 1.0) {
            _playbackPosition = 1.0;
            _playing = false;
            _playTimer?.cancel();
          }
        });
      });
    }
  }

  // ── Delayed Live Mode ──

  void _startDelayedLiveMode() {
    setState(() => _loading = false);
    _delayedPollTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _pollDelayedTracks(),
    );
    _pollDelayedTracks();
  }

  Future<void> _pollDelayedTracks() async {
    if (!mounted) return;
    final cutoff = DateTime.now().subtract(widget.delayDuration!);

    try {
      // The server applies the viewer delay (and hides positions from
      // competitors while they race); the cutoff trims the trails to match.
      final boats = await _tracking.watchDelayedPositions(widget.eventId).first;
      final newBoats = <_ReplayBoat>[];
      for (var i = 0; i < boats.length; i++) {
        final b = boats[i];
        final pts = await _tracking.getTrack(
          widget.eventId,
          b.boatKey,
          until: cutoff,
        );
        final points = (pts.length > 500 ? pts.sublist(pts.length - 500) : pts)
            .map(_toApp)
            .toList();
        newBoats.add(
          _ReplayBoat(
            key: b.boatKey,
            sailNumber: b.sailNumber,
            boatName: b.boatName,
            color: _boatColors[i % _boatColors.length],
            points: points,
          ),
        );
      }

      if (mounted) {
        setState(() {
          _boats.clear();
          _boats.addAll(newBoats);
        });
      }
    } catch (_) {}
  }

  // ── Build ──

  @override
  Widget build(BuildContext context) {
    final isDelayed = widget.delayDuration != null;

    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: Colors.grey)),
          ],
        ),
      );
    } else {
      body = Column(
        children: [
          // Header bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: isDelayed ? Colors.red.shade50 : Colors.indigo.shade50,
            child: Row(
              children: [
                Icon(
                  isDelayed ? Icons.live_tv : Icons.replay,
                  size: 18,
                  color: isDelayed ? Colors.red : Colors.indigo,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isDelayed
                        ? 'DELAYED LIVE — ${widget.delayDuration!.inMinutes}min delay'
                        : widget.eventName,
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: isDelayed ? Colors.red : Colors.indigo,
                    ),
                  ),
                ),
                // Boat count
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${_boats.length} boat${_boats.length == 1 ? '' : 's'}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          // Map
          Expanded(child: _buildMap(isDelayed)),
          // Playback controls (replay mode only)
          if (!isDelayed) _buildPlaybackControls(),
          // Legend
          _buildLegend(),
        ],
      );
    }

    if (widget.embedded) return body;

    return Scaffold(
      appBar: AppBar(
        title: Text(isDelayed ? 'Delayed Live View' : 'Race Replay'),
      ),
      body: body,
    );
  }

  Widget _buildMap(bool isDelayed) {
    final lines = <RaceMapLine>[];
    final pins = <RaceMapPin>[];

    for (final boat in _boats) {
      List<TrackPoint> visiblePoints;

      if (isDelayed) {
        visiblePoints = boat.points;
      } else if (_raceStart != null && _totalDuration.inSeconds > 0) {
        final currentTime = _raceStart!.add(
          Duration(
            milliseconds: (_totalDuration.inMilliseconds * _playbackPosition)
                .round(),
          ),
        );
        visiblePoints = boat.points
            .where((p) => !p.timestamp.isAfter(currentTime))
            .toList();
      } else {
        visiblePoints = boat.points;
      }

      final boatId = '${boat.sailNumber}_${boat.boatName}';
      if (visiblePoints.length >= 2) {
        lines.add(
          RaceMapLine(
            id: 'replay_$boatId',
            points: visiblePoints.map((p) => LatLng(p.lat, p.lon)).toList(),
            color: boat.color.withValues(alpha: 0.7),
            width: 3.0,
          ),
        );
      }

      // Current position marker
      if (visiblePoints.isNotEmpty) {
        final last = visiblePoints.last;
        double? heading = last.heading;
        if (heading == null && visiblePoints.length >= 2) {
          final prev = visiblePoints[visiblePoints.length - 2];
          if (prev.lat != last.lat || prev.lon != last.lon) {
            heading = bearingDegrees(prev.lat, prev.lon, last.lat, last.lon);
          }
        }
        final label = boat.sailNumber.isNotEmpty
            ? boat.sailNumber
            : boat.boatName;
        final pos = LatLng(last.lat, last.lon);
        pins.add(
          RaceMapPin(
            id: 'replay_pin_$boatId',
            position: pos,
            label: label.isEmpty ? 'Boat' : label,
            shortLabel: label.isEmpty ? 'Boat' : label,
            subtitle: '${(last.speedKnots ?? 0).toStringAsFixed(1)} kn',
            color: boat.color,
            kind: RaceMapPinKind.boat,
            heading: heading,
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
                      color: boat.color,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.sailing,
                          color: Colors.white,
                          size: 11,
                        ),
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
                    '${(last.speedKnots ?? 0).toStringAsFixed(1)} kn',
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
    }

    // Determine center from data
    LatLng center = ref.watch(clubMapConfigProvider).center;
    if (_boats.isNotEmpty && _boats.first.points.isNotEmpty) {
      final p = _boats.first.points.first;
      center = LatLng(p.lat, p.lon);
    }

    return RaceMapView(
      controller: _mapController,
      initialCenter: center,
      initialZoom: 14.0,
      lines: lines,
      pins: pins,
    );
  }

  Widget _buildPlaybackControls() {
    final elapsed = _elapsed;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      color: Colors.grey.shade100,
      child: Column(
        children: [
          // Time scrubber
          Row(
            children: [
              Text(
                _formatDuration(elapsed),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Expanded(
                child: Slider(
                  value: _playbackPosition,
                  onChanged: (v) {
                    setState(() => _playbackPosition = v);
                  },
                ),
              ),
              Text(
                _formatDuration(_totalDuration),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: Colors.grey,
                ),
              ),
            ],
          ),
          // Controls
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              IconButton(
                tooltip: 'Back 20 seconds',
                icon: const Icon(Icons.replay),
                onPressed: _playbackPosition > 0
                    ? () => _stepPlayback(-20)
                    : null,
              ),
              IconButton(
                tooltip: _playing ? 'Pause' : 'Play',
                icon: Icon(_playing ? Icons.pause : Icons.play_arrow, size: 32),
                onPressed: _togglePlayback,
              ),
              IconButton(
                tooltip: 'Forward 20 seconds',
                icon: const Icon(Icons.redo),
                onPressed:
                    _totalDuration > Duration.zero && _playbackPosition < 1
                    ? () => _stepPlayback(20)
                    : null,
              ),
              const SizedBox(width: 16),
              // Speed selector
              SegmentedButton<double>(
                segments: const [
                  ButtonSegment(value: 1.0, label: Text('1x')),
                  ButtonSegment(value: 5.0, label: Text('5x')),
                  ButtonSegment(value: 10.0, label: Text('10x')),
                  ButtonSegment(value: 30.0, label: Text('30x')),
                ],
                selected: {_playbackSpeed},
                onSelectionChanged: (v) =>
                    setState(() => _playbackSpeed = v.first),
                style: ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  textStyle: WidgetStatePropertyAll(
                    const TextStyle(fontSize: 11),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLegend() {
    if (_boats.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Wrap(
        spacing: 12,
        runSpacing: 4,
        children: _boats.map((b) {
          final label = b.sailNumber.isNotEmpty ? b.sailNumber : b.boatName;
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 12, height: 3, color: b.color),
              const SizedBox(width: 4),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          );
        }).toList(),
      ),
    );
  }

  String _formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    if (h > 0) {
      return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
}

class _ReplayBoat {
  const _ReplayBoat({
    required this.key,
    required this.sailNumber,
    required this.boatName,
    required this.color,
    required this.points,
  });

  final String key;
  final String sailNumber;
  final String boatName;
  final Color color;
  final List<TrackPoint> points;
}
