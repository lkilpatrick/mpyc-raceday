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

  d.TrackingRepository? _tracking;
  String? _clubId;
  Timer? _streamTimer;
  bool _running = false;

  /// The 6 checked-in demo boats (first 6 from DemoModeService._sampleBoats).
  static const _demoBoats = [
    _DemoBoat('DEMO-101', 'Salty Dog', 'DEMO_101'),
    _DemoBoat('DEMO-107', 'Sea Breeze', 'DEMO_107'),
    _DemoBoat('DEMO-112', 'Windward', 'DEMO_112'),
    _DemoBoat('DEMO-22', 'Tequila Sunrise', 'DEMO_22'),
    _DemoBoat('DEMO-44', 'Margarita', 'DEMO_44'),
    _DemoBoat('DEMO-747', 'Fast Forward', 'DEMO_747'),
  ];

  /// Course waypoints — a triangular course near Monterey Peninsula YC.
  static const _baseLat = 36.6002;
  static const _baseLon = -121.8947;

  final _rand = Random();
  final Map<String, _BoatSimState> _states = {};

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

  d.TrackingRepository _repo() =>
      _tracking ??= SupabaseTrackingRepository(Supabase.instance.client);

  /// Start streaming mock GPS for all 6 demo boats.
  void startStreaming(String eventId) {
    if (_running) return;
    _running = true;

    for (var i = 0; i < _demoBoats.length; i++) {
      final boat = _demoBoats[i];
      _states[boat.boatKey] = _BoatSimState(
        lat: _baseLat + (i * 0.0002) + (_rand.nextDouble() * 0.0001),
        lon: _baseLon + (i * 0.0003) + (_rand.nextDouble() * 0.0001),
        heading: 45.0 + (i * 5.0),
        speedKnots: 4.0 + _rand.nextDouble() * 2.0,
        waypointIndex: 0,
      );
    }

    unawaited(_emitTick(eventId, storePoints: false));

    _streamTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      unawaited(_advanceAllBoats(eventId));
    });
  }

  /// Stop streaming.
  void stopStreaming() {
    _running = false;
    _streamTimer?.cancel();
    _streamTimer = null;
    _states.clear();
  }

  bool get isRunning => _running;

  static const _waypoints = [
    [0.008, 0.002],
    [0.003, -0.008],
    [-0.002, 0.001],
    [0.0, 0.0],
  ];

  Future<void> _advanceAllBoats(String eventId) async {
    if (!_running) return;

    for (final boat in _demoBoats) {
      final state = _states[boat.boatKey];
      if (state == null) continue;

      final wp = _waypoints[state.waypointIndex % _waypoints.length];
      final targetLat = _baseLat + wp[0];
      final targetLon = _baseLon + wp[1];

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

      final drift = (_rand.nextDouble() - 0.5) * 0.0001;
      final speedFactor = state.speedKnots * 0.00009;
      final headingRad = state.heading * pi / 180;
      state.lat += cos(headingRad) * speedFactor + drift;
      state.lon += sin(headingRad) * speedFactor + drift;

      final distToWp = sqrt(
        pow(state.lat - targetLat, 2) + pow(state.lon - targetLon, 2),
      );
      if (distToWp < 0.001) {
        state.waypointIndex++;
      }
    }

    await _emitTick(eventId, storePoints: true);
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
        status: 'racing',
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
}
