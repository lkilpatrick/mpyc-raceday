import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:raceday_domain/data.dart' show RaceSessionStatus;
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../../core/backend_providers.dart';
import '../../../../core/location_stream.dart';
import '../../../../core/race_day_providers.dart';
import '../../../auth/data/auth_providers.dart';
import '../../application/pending_tracks.dart';
import '../../application/race_location_settings.dart';
import '../../application/race_track_recorder.dart';
import '../../data/models/race_track.dart';

class RaceModeScreen extends ConsumerStatefulWidget {
  const RaceModeScreen({super.key, this.embedded = false});

  /// When true, omits the Scaffold/AppBar (used inside MobileShell tabs).
  final bool embedded;

  @override
  ConsumerState<RaceModeScreen> createState() => _RaceModeScreenState();
}

class _RaceModeScreenState extends ConsumerState<RaceModeScreen> {
  // State
  _RaceState _state = _RaceState.idle;
  DateTime? _startTime;
  DateTime? _finishTime;
  final List<TrackPoint> _trackPoints = [];
  StreamSubscription<Position>? _positionSub;
  Timer? _elapsedTimer;
  Duration _elapsed = Duration.zero;
  bool _uploading = false;

  // Race metadata
  String _eventId = '';
  String _eventName = '';
  String _courseId = '';

  RaceTrackRecorder? _recorder;

  RaceTrackRecorder? get _rec {
    if (_recorder != null) return _recorder;
    final clubId = ref.read(currentClubIdProvider);
    final uid = ref.read(currentUidProvider);
    if (clubId == null || uid == null || _eventId.isEmpty) return null;
    final member = ref.read(currentUserProvider).value;
    return _recorder = RaceTrackRecorder(
      clubId: clubId,
      eventId: _eventId,
      boatKey: uid,
      userId: uid,
      sailNumber: member?.sailNumber ?? '',
      boatName: member?.boatName ?? '',
      boatClass: member?.boatClass,
      tracking: ref.read(trackingRepositoryProvider),
      // Keeps unsent points on the phone if the app closes without signal.
      pending: ref.read(pendingTrackStoreProvider),
    );
  }

  // Stats
  double _currentSpeedKnots = 0;
  double _maxSpeedKnots = 0;
  double _totalDistanceNm = 0;

  @override
  void initState() {
    super.initState();
    _loadTodaysEvent();
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _elapsedTimer?.cancel();
    WakelockPlus.disable();
    unawaited(_recorder?.dispose());
    super.dispose();
  }

  Future<void> _loadTodaysEvent() async {
    try {
      final club = await ref.read(currentClubProvider.future);
      if (club == null) return;
      final events = await ref
          .read(raceEventRepositoryProvider)
          .watchTodaysEvents(club.id)
          .first;
      if (events.isNotEmpty && mounted) {
        final e = events.first;
        setState(() {
          _eventId = e.id;
          _eventName = e.name.isEmpty ? 'Race Day' : e.name;
          _courseId = e.courseId ?? '';
        });
      }
    } catch (_) {}
  }

  Future<bool> _ensureLocationPermission() async {
    final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please enable location services')),
        );
      }
      return false;
    }

    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Location permission required for race tracking'),
          ),
        );
      }
      return false;
    }
    return true;
  }

  Future<void> _startRace() async {
    if (!await _ensureLocationPermission()) return;

    unawaited(HapticFeedback.heavyImpact());
    unawaited(WakelockPlus.enable());

    setState(() {
      _state = _RaceState.racing;
      _startTime = DateTime.now();
      _trackPoints.clear();
      _totalDistanceNm = 0;
      _maxSpeedKnots = 0;
      _elapsed = Duration.zero;
    });

    // Start elapsed timer
    _elapsedTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _startTime != null) {
        setState(() {
          _elapsed = DateTime.now().difference(_startTime!);
        });
      }
    });

    // Start GPS stream — active-race background updates every ~5s, DB flush 20s
    _positionSub = positionUpdates(
      settings: buildRaceLocationSettings(
        notificationText: _eventName.isEmpty
            ? 'Recording boat position during race'
            : '$_eventName · Recording boat position',
      ),
    ).listen(_onPosition);
  }

  void _onPosition(Position pos) {
    final speedKnots = pos.speed * 1.94384; // m/s to knots
    final point = TrackPoint(
      lat: pos.latitude,
      lon: pos.longitude,
      timestamp: DateTime.now(),
      speedKnots: speedKnots,
      heading: pos.heading,
      accuracy: pos.accuracy,
    );

    // Calculate distance from last point
    if (_trackPoints.isNotEmpty) {
      final last = _trackPoints.last;
      final distMeters = Geolocator.distanceBetween(
        last.lat,
        last.lon,
        pos.latitude,
        pos.longitude,
      );
      _totalDistanceNm += distMeters / 1852.0; // meters to nautical miles
    }

    setState(() {
      _trackPoints.add(point);
      _currentSpeedKnots = speedKnots;
      if (speedKnots > _maxSpeedKnots) _maxSpeedKnots = speedKnots;
    });

    // Store the track in batches (feeds the delayed viewer map) and
    // broadcast the live position to RC (throttled).
    unawaited(_rec?.record(point));
    _writeLivePosition(pos, speedKnots);
  }

  DateTime? _lastLiveWrite;

  void _writeLivePosition(Position pos, double speedKnots) {
    final now = DateTime.now();
    // Throttle to once every 10 seconds
    if (_lastLiveWrite != null &&
        now.difference(_lastLiveWrite!).inSeconds < 10) {
      return;
    }
    _lastLiveWrite = now;

    unawaited(_rec?.publish(_trackPoints.last));
  }

  Future<void> _finishRace() async {
    unawaited(HapticFeedback.heavyImpact());

    // Confirm finish
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Finish Race?'),
        content: Text(
          'Elapsed: ${_formatDuration(_elapsed)}\n'
          'Distance: ${_totalDistanceNm.toStringAsFixed(2)} NM\n'
          'Points recorded: ${_trackPoints.length}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Keep Racing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Finish'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    _stopTracking();
  }

  /// Ends tracking: on Finish, or when the RC abandons the race.
  void _stopTracking() {
    unawaited(_positionSub?.cancel());
    _elapsedTimer?.cancel();
    unawaited(WakelockPlus.disable());

    unawaited(_recorder?.dispose());

    setState(() {
      _state = _RaceState.finished;
      _finishTime = DateTime.now();
    });
  }

  Future<void> _uploadTrack() async {
    if (_trackPoints.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No GPS data to upload')));
      return;
    }

    setState(() => _uploading = true);

    try {
      final avgSpeed = _trackPoints.isNotEmpty
          ? _trackPoints.map((p) => p.speedKnots ?? 0).reduce((a, b) => a + b) /
                _trackPoints.length
          : 0.0;

      final rec = _rec;
      if (rec == null) {
        throw StateError('No race today to attach this track to');
      }
      final uploaded = await rec.finish(
        startedAt: _startTime,
        finishedAt: _finishTime,
        distanceNm: _totalDistanceNm,
        maxSpeedKts: _maxSpeedKnots,
        avgSpeedKts: avgSpeed,
        courseId: _courseId.isEmpty ? null : _courseId,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              uploaded
                  ? 'Track uploaded! ${_trackPoints.length} points, '
                        '${_totalDistanceNm.toStringAsFixed(2)} NM'
                  : 'No signal: your track is saved on this phone and '
                        'will upload when you are back in range.',
            ),
          ),
        );
        setState(() => _state = _RaceState.uploaded);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Upload failed: $e')));
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  void _resetRace() {
    setState(() {
      _state = _RaceState.idle;
      _startTime = null;
      _finishTime = null;
      _trackPoints.clear();
      _totalDistanceNm = 0;
      _maxSpeedKnots = 0;
      _currentSpeedKnots = 0;
      _elapsed = Duration.zero;
      _recorder = null;
    });
  }

  String _formatDuration(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    if (h > 0) return '${h}h ${m}m ${s}s';
    return '${m}m ${s}s';
  }

  Widget _buildBody(bool isRacing) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          // Event info
          if (_eventName.isNotEmpty)
            Card(
              color: isRacing ? Colors.white.withValues(alpha: 0.1) : null,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(
                      Icons.sailing,
                      color: isRacing ? Colors.white70 : Colors.indigo,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _eventName,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: isRacing ? Colors.white : null,
                            ),
                          ),
                          if (_courseId.isNotEmpty)
                            Text(
                              'Course: $_courseId',
                              style: TextStyle(
                                fontSize: 12,
                                color: isRacing ? Colors.white60 : Colors.grey,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 16),

          if (_state == _RaceState.idle) ...[
            const Spacer(),
            Icon(Icons.gps_fixed, size: 64, color: Colors.green.shade600),
            const SizedBox(height: 12),
            Text(
              'Ready to Track',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'Record your speed, distance, and GPS track during the race.\n'
              'Your screen stays awake while tracking.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
          ],

          // Timer display
          if (_state != _RaceState.idle) ...[
            Text(
              _formatDuration(_elapsed),
              style: TextStyle(
                fontSize: 48,
                fontWeight: FontWeight.bold,
                fontFamily: 'monospace',
                color: isRacing ? Colors.white : null,
              ),
            ),
            const SizedBox(height: 8),
            if (_startTime != null)
              Text(
                'Started ${DateFormat.jm().format(_startTime!)}',
                style: TextStyle(
                  fontSize: 13,
                  color: isRacing ? Colors.white60 : Colors.grey,
                ),
              ),
            if (_finishTime != null)
              Text(
                'Finished ${DateFormat.jm().format(_finishTime!)}',
                style: const TextStyle(fontSize: 13, color: Colors.green),
              ),
          ],

          const SizedBox(height: 24),

          // Stats grid
          if (_state != _RaceState.idle)
            Row(
              children: [
                _StatTile(
                  label: 'Speed',
                  value: _currentSpeedKnots.toStringAsFixed(1),
                  unit: 'kts',
                  isRacing: isRacing,
                ),
                const SizedBox(width: 8),
                _StatTile(
                  label: 'Max',
                  value: _maxSpeedKnots.toStringAsFixed(1),
                  unit: 'kts',
                  isRacing: isRacing,
                ),
                const SizedBox(width: 8),
                _StatTile(
                  label: 'Distance',
                  value: _totalDistanceNm.toStringAsFixed(2),
                  unit: 'NM',
                  isRacing: isRacing,
                ),
                const SizedBox(width: 8),
                _StatTile(
                  label: 'Points',
                  value: _trackPoints.length.toString(),
                  unit: '',
                  isRacing: isRacing,
                ),
              ],
            ),

          const Spacer(),

          // Action buttons
          if (_state == _RaceState.idle) ...[
            SizedBox(
              width: double.infinity,
              height: 80,
              child: FilledButton.icon(
                onPressed: _startRace,
                icon: const Icon(Icons.play_arrow, size: 32),
                label: const Text(
                  'Start GPS Tracking',
                  style: TextStyle(fontSize: 20),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.green,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'GPS tracking will begin when you start',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ],

          if (_state == _RaceState.racing) ...[
            // GPS indicator
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.gps_fixed,
                  size: 14,
                  color: _trackPoints.isNotEmpty ? Colors.green : Colors.orange,
                ),
                const SizedBox(width: 4),
                Text(
                  _trackPoints.isNotEmpty
                      ? 'GPS tracking active — ${_trackPoints.length} points'
                      : 'Acquiring GPS...',
                  style: TextStyle(
                    fontSize: 12,
                    color: _trackPoints.isNotEmpty
                        ? Colors.green
                        : Colors.orange,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 80,
              child: FilledButton.icon(
                onPressed: _finishRace,
                icon: const Icon(Icons.stop, size: 32),
                label: const Text(
                  'STOP TRACKING',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                ),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.red,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
          ],

          if (_state == _RaceState.finished) ...[
            SizedBox(
              width: double.infinity,
              height: 56,
              child: FilledButton.icon(
                onPressed: _uploading ? null : _uploadTrack,
                icon: _uploading
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.cloud_upload),
                label: Text(_uploading ? 'Uploading...' : 'Upload Track'),
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.blue,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _resetRace,
              child: const Text('Discard & Start Over'),
            ),
          ],

          if (_state == _RaceState.uploaded) ...[
            const Icon(Icons.check_circle, size: 48, color: Colors.green),
            const SizedBox(height: 8),
            const Text(
              'Track uploaded successfully!',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.green,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _resetRace, child: const Text('New Race')),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () {
                if (widget.embedded) {
                  _resetRace();
                } else {
                  Navigator.pop(context);
                }
              },
              child: const Text('Done'),
            ),
          ],

          const SizedBox(height: 16),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_eventId.isNotEmpty) {
      // The RC abandoned the race: tracking stops, as it does on Finish.
      ref.listen(raceEventProvider(_eventId), (_, next) {
        if (next.value?.sessionStatus == RaceSessionStatus.abandoned &&
            _state == _RaceState.racing) {
          _stopTracking();
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            const SnackBar(
              content: Text('Race abandoned by RC. Tracking stopped.'),
              backgroundColor: Colors.red,
            ),
          );
        }
      });
    }
    final isRacing = _state == _RaceState.racing;
    final bgColor = isRacing ? const Color(0xFF0D1B2A) : null;
    final body = _buildBody(isRacing);

    if (widget.embedded) {
      return Container(
        color: bgColor,
        child: SafeArea(child: body),
      );
    }

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        title: const Text('Race Mode'),
        backgroundColor: isRacing ? const Color(0xFF0D1B2A) : null,
        foregroundColor: isRacing ? Colors.white : null,
      ),
      body: body,
    );
  }
}

enum _RaceState { idle, racing, finished, uploaded }

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.unit,
    required this.isRacing,
  });

  final String label;
  final String value;
  final String unit;
  final bool isRacing;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        decoration: BoxDecoration(
          color: isRacing
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.grey.shade100,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                color: isRacing ? Colors.white60 : Colors.grey,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isRacing ? Colors.white : null,
              ),
            ),
            if (unit.isNotEmpty)
              Text(
                unit,
                style: TextStyle(
                  fontSize: 10,
                  color: isRacing ? Colors.white60 : Colors.grey,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
