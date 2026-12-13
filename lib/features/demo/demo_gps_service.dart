import 'dart:async';
import 'dart:math';

import 'package:raceday_backend_supabase/raceday_backend_supabase.dart';
import 'package:raceday_domain/data.dart' as d;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_config.dart';

/// Generates and streams mock GPS data for the 6 demo boats
/// when a demo race starts. Simulates boats sailing a triangular
/// course with realistic speed variations and headings.
class DemoGpsService {
  DemoGpsService({d.TrackingRepository? tracking, String? clubId})
    : _tracking = tracking,
      _clubId = clubId;

  /// One simulation per app. It outlives the screen that started it, so the
  /// fleet keeps sailing while the race committee records finishes.
  static final DemoGpsService shared = DemoGpsService();

  static const _tick = Duration(seconds: 3);

  d.TrackingRepository? _tracking;
  String? _clubId;
  Timer? _streamTimer;
  bool _running = false;

  /// Bumped by every start and stop, so a start that is still loading the
  /// course when the race is abandoned (or restarted) never sets off a
  /// second fleet.
  int _generation = 0;

  /// The 6 checked-in demo boats (first 6 from DemoModeService._sampleBoats).
  static const _demoBoats = [
    _DemoBoat('DEMO-101', 'Salty Dog', 'DEMO_101'),
    _DemoBoat('DEMO-107', 'Sea Breeze', 'DEMO_107'),
    _DemoBoat('DEMO-112', 'Windward', 'DEMO_112'),
    _DemoBoat('DEMO-22', 'Tequila Sunrise', 'DEMO_22'),
    _DemoBoat('DEMO-44', 'Margarita', 'DEMO_44'),
    _DemoBoat('DEMO-747', 'Fast Forward', 'DEMO_747'),
  ];

  /// Fallback Monterey Bay coordinates (MPYC Mark 1) if club marks fail to load.
  static const _baseLat = 36.6054;
  static const _baseLon = -121.8869;

  final _rand = Random();
  final Map<String, _BoatSimState> _states = {};
  List<(double, double)> _courseWaypoints = const [];
  String? _eventId;

  /// True when boats sail a real course once and stop at its finish. The
  /// fallback loop never finishes.
  bool _finishes = false;

  /// The marks of a course in sailing order. The start line is at mark 1
  /// unless the sequence names its own start, and the last entry is the
  /// finish, so nothing is appended after it.
  static List<(double, double)> courseWaypoints(
    List<dynamic> sequence,
    Map<String, (double, double)> marks,
  ) {
    final points = <(double, double)>[];
    final legs = sequence.whereType<Map>().toList();
    final hasStart = legs.isNotEmpty && legs.first['isStart'] == true;
    if (!hasStart && marks['1'] != null) points.add(marks['1']!);
    for (final leg in legs) {
      final mark = marks[leg['markCode'] as String?];
      if (mark != null) points.add(mark);
    }
    return points;
  }

  /// Moves a point [knots] for one tick on [headingDeg], in true distance.
  static (double, double) advance(
    double lat,
    double lon,
    double headingDeg,
    double knots, {
    Duration tick = _tick,
  }) {
    final metres = knots * 1852 / 3600 * tick.inMilliseconds / 1000;
    final rad = headingDeg * pi / 180;
    final dLat = metres * cos(rad) / 111320;
    final dLon = metres * sin(rad) / (111320 * cos(lat * pi / 180));
    return (lat + dLat, lon + dLon);
  }

  Future<String?> _resolveClubId() async {
    if (_clubId != null && _clubId!.isNotEmpty) return _clubId;
    final row = await Supabase.instance.client
        .from('clubs')
        .select('id')
        .eq('slug', AppConfig.clubSlug)
        .maybeSingle();
    _clubId = row?['id'] as String?;
    return _clubId;
  }

  /// Load real club course marks from Supabase so demo boats sail the real
  /// marks on Google Maps (Android), Apple Maps (iOS), and CARTO (web).
  Future<void> _loadRealCourseWaypoints(String eventId) async {
    try {
      final clubId = await _resolveClubId();
      if (clubId == null) return;
      final db = Supabase.instance.client;
      final marksRows = await db
          .from('marks')
          .select('code, latitude, longitude')
          .eq('club_id', clubId);
      final byCode = <String, (double, double)>{};
      for (final r in marksRows) {
        final code = r['code'] as String?;
        final lat = (r['latitude'] as num?)?.toDouble();
        final lon = (r['longitude'] as num?)?.toDouble();
        if (code != null && lat != null && lon != null) {
          byCode[code] = (lat, lon);
        }
      }
      if (byCode.isEmpty) return;

      // Prefer the event's selected course sequence if set.
      final eventRow = await db
          .from('race_events')
          .select('course_id')
          .eq('id', eventId)
          .maybeSingle();
      final courseId = eventRow?['course_id'] as String?;
      final points = <(double, double)>[];
      if (courseId != null && courseId.isNotEmpty) {
        final courseRow = await db
            .from('courses')
            .select('sequence')
            .eq('id', courseId)
            .maybeSingle();
        final seq = courseRow?['sequence'] as List?;
        if (seq != null) {
          points.addAll(courseWaypoints(seq, byCode));
        }
      }

      if (points.length < 2) {
        for (final code in ['1', 'X', 'A', 'B', '1']) {
          if (byCode[code] != null) points.add(byCode[code]!);
        }
      }
      if (points.length >= 2) {
        _courseWaypoints = points;
        _finishes = true;
      }
    } catch (_) {
      // Fall back to default coordinates if offline.
    }
  }

  d.TrackingRepository _repo() =>
      _tracking ??= SupabaseTrackingRepository(Supabase.instance.client);

  /// Start streaming mock GPS for all 6 demo boats around the real course marks.
  void startStreaming(String eventId) {
    if (_running && _eventId == eventId) return;
    if (_running) stopStreaming();
    _running = true;
    _eventId = eventId;
    _finishes = false;
    unawaited(_initAndStart(eventId, ++_generation));
  }

  Future<void> _initAndStart(String eventId, int generation) async {
    await _loadRealCourseWaypoints(eventId);
    if (!_running || generation != _generation) return;
    final start = _courseWaypoints.isNotEmpty
        ? _courseWaypoints.first
        : (_baseLat, _baseLon);

    for (var i = 0; i < _demoBoats.length; i++) {
      final boat = _demoBoats[i];
      _states[boat.boatKey] = _BoatSimState(
        lat: start.$1 + (i * 0.0002) + (_rand.nextDouble() * 0.0001),
        lon: start.$2 + (i * 0.0003) + (_rand.nextDouble() * 0.0001),
        heading: 45.0 + (i * 5.0),
        speedKnots: 4.0 + _rand.nextDouble() * 2.0,
        waypointIndex: _courseWaypoints.length > 1 ? 1 : 0,
      );
    }

    await _emitTick(eventId, storePoints: false);

    _streamTimer?.cancel();
    _streamTimer = Timer.periodic(_tick, (_) {
      if (generation != _generation) return;
      unawaited(_advanceAllBoats(eventId));
    });
  }

  /// Stop streaming.
  void stopStreaming() {
    _generation++;
    _running = false;
    _eventId = null;
    _streamTimer?.cancel();
    _streamTimer = null;
    _states.clear();
  }

  bool get isRunning => _running;

  static const _fallbackWaypoints = [
    (_baseLat + 0.008, _baseLon + 0.002),
    (_baseLat + 0.003, _baseLon - 0.008),
    (_baseLat - 0.002, _baseLon + 0.001),
    (_baseLat, _baseLon),
  ];

  Future<void> _advanceAllBoats(String eventId) async {
    if (!_running) return;
    final waypoints = _courseWaypoints.isNotEmpty
        ? _courseWaypoints
        : _fallbackWaypoints;

    for (final boat in _demoBoats) {
      final state = _states[boat.boatKey];
      if (state == null || state.finished) continue;

      final wp = waypoints[state.waypointIndex % waypoints.length];
      final targetLat = wp.$1;
      final targetLon = wp.$2;

      final dLat = targetLat - state.lat;
      final dLon = targetLon - state.lon;
      final targetHeading = (atan2(dLon, dLat) * 180 / pi) % 360;

      var headingDiff = targetHeading - state.heading;
      if (headingDiff > 180) headingDiff -= 360;
      if (headingDiff < -180) headingDiff += 360;
      state.heading += headingDiff.clamp(-15, 15);
      state.heading = state.heading % 360;

      final baseSpeed = 4.0 + (_demoBoats.indexOf(boat) * 0.3);
      final gust = (_rand.nextDouble() - 0.3) * 1.5;
      state.speedKnots = (baseSpeed + gust).clamp(2.0, 8.0);

      final next = advance(
        state.lat,
        state.lon,
        state.heading,
        state.speedKnots,
      );
      state.lat = next.$1;
      state.lon = next.$2;

      // About 50 m: close enough to count as rounding the mark.
      final distToWp = sqrt(
        pow(state.lat - targetLat, 2) + pow(state.lon - targetLon, 2),
      );
      if (distToWp < 0.0005) {
        state.waypointIndex++;
        if (_finishes && state.waypointIndex >= waypoints.length) {
          state.finished = true;
          state.speedKnots = 0;
        }
      }
    }

    await _emitTick(eventId, storePoints: true);
    if (_states.isNotEmpty && _states.values.every((s) => s.finished)) {
      stopStreaming();
    }
  }

  Future<void> _emitTick(String eventId, {required bool storePoints}) async {
    if (!_running) return;
    final clubId = await _resolveClubId();
    if (clubId == null || !_running) return;
    final tracking = _repo();
    final now = DateTime.now().toUtc();

    for (final boat in _demoBoats) {
      final state = _states[boat.boatKey];
      if (state == null) continue;

      final pos = d.LivePosition(
        eventId: eventId,
        boatKey: boat.boatKey,
        lat: state.lat,
        lon: state.lon,
        sailNumber: boat.sailNumber,
        boatName: boat.boatName,
        speedKts: state.speedKnots,
        heading: state.heading,
        accuracyM: 5.0,
        source: 'demo',
        status: state.finished ? 'finished' : 'racing',
        updatedAt: now,
      );

      try {
        await tracking.publishLive(clubId, pos);
        if (storePoints) {
          await tracking.uploadBatch(
            clubId,
            eventId,
            boat.boatKey,
            [
              d.TrackPoint(
                lat: state.lat,
                lon: state.lon,
                recordedAt: now,
                speedKts: state.speedKnots,
                heading: state.heading,
                accuracyM: 3.0 + _rand.nextDouble() * 2.0,
              ),
            ],
            sailNumber: boat.sailNumber,
            boatName: boat.boatName,
          );
        }
      } catch (_) {
        // Non-fatal in demo mode.
      }
    }
  }

  /// Clean up live positions for demo boats.
  Future<void> cleanupLivePositions() async {
    final clubId = await _resolveClubId();
    if (clubId == null) return;
    final keys = _demoBoats.map((b) => b.boatKey).toList();
    await Supabase.instance.client
        .from('live_positions')
        .delete()
        .eq('club_id', clubId)
        .inFilter('boat_key', keys);
  }
}

class _DemoBoat {
  const _DemoBoat(this.sailNumber, this.boatName, this.boatKey);
  final String sailNumber;
  final String boatName;
  final String boatKey;
}

class _BoatSimState {
  _BoatSimState({
    required this.lat,
    required this.lon,
    required this.heading,
    required this.speedKnots,
    required this.waypointIndex,
  });

  double lat;
  double lon;
  double heading;
  double speedKnots;
  int waypointIndex;
  bool finished = false;
}
