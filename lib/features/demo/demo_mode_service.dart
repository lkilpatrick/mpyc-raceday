import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/app_config.dart';
import '../../core/current_user.dart';

/// Service to create a demo race event with sample boats and check-ins
/// for testing features without affecting real data or sending notifications.
class DemoModeService {
  static SupabaseClient get _db => Supabase.instance.client;

  static const _demoSailPrefix = 'DEMO-';

  /// Sample boats for the demo fleet.
  static const _sampleBoats = [
    _SampleBoat('Shields', '101', 'Salty Dog', 'John Smith', null),
    _SampleBoat('Shields', '107', 'Sea Breeze', 'Jane Doe', null),
    _SampleBoat('Shields', '112', 'Windward', 'Bob Wilson', null),
    _SampleBoat('Santana 22', '22', 'Tequila Sunrise', 'Mike Johnson', 204),
    _SampleBoat('Santana 22', '44', 'Margarita', 'Sarah Lee', 204),
    _SampleBoat('PHRF A', '747', 'Fast Forward', 'Tom Brown', 84),
    _SampleBoat('PHRF A', '1234', 'Velocity', 'Lisa Chen', 72),
    _SampleBoat('PHRF B', '55', 'Easy Rider', 'Dave Miller', 150),
    _SampleBoat('PHRF B', '88', 'Lazy Days', 'Amy Taylor', 168),
    _SampleBoat('PHRF B', '333', 'Wind Dancer', 'Chris Davis', 144),
  ];

  static String _dateOnly(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static Future<String> _clubId() async {
    final row = await _db
        .from('clubs')
        .select('id')
        .eq('slug', AppConfig.clubSlug)
        .maybeSingle();
    final id = row?['id'] as String?;
    if (id == null || id.isEmpty) {
      throw StateError('Club "${AppConfig.clubSlug}" not found');
    }
    return id;
  }

  static String? _nullableUserId() {
    final uid = currentUserId();
    return uid.isEmpty ? null : uid;
  }

  /// Check if a demo race already exists for today.
  static Future<String?> getTodaysDemoEventId() async {
    final clubId = await _clubId();
    final today = _dateOnly(DateTime.now());
    final rows = await _db
        .from('race_events')
        .select('id')
        .eq('club_id', clubId)
        .eq('event_date', today)
        .eq('is_demo', true)
        .limit(1);
    if (rows.isEmpty) return null;
    return rows.first['id'] as String?;
  }

  /// Create a full demo race: event + boats + check-ins.
  static Future<String> createDemoRace() async {
    final existing = await getTodaysDemoEventId();
    if (existing != null) return existing;

    final clubId = await _clubId();
    final uid = _nullableUserId();
    final now = DateTime.now();

    // 1. Create demo race event.
    final inserted = await _db
        .from('race_events')
        .insert({
          'club_id': clubId,
          'name': 'Demo Race Day',
          'event_date': _dateOnly(now),
          'start_time': '10:00:00',
          'status': 'scheduled',
          'session_status': 'setup',
          'is_demo': true,
          'created_by': ?uid,
          'notes': 'Auto-generated demo race for testing. Safe to delete.',
        })
        .select('id')
        .single();
    final eventId = inserted['id'] as String;

    // 2. Upsert sample boats into fleet (prefixed sail_number avoids collisions).
    final boatIds = await _ensureDemoBoats(clubId);

    // 3. Check in the first 6 boats.
    await _insertSampleCheckins(clubId, eventId, boatIds, uid);

    return eventId;
  }

  static Future<List<String>> _ensureDemoBoats(String clubId) async {
    final rows = _sampleBoats
        .map(
          (b) => {
            'club_id': clubId,
            'sail_number': '$_demoSailPrefix${b.sailNumber}',
            'boat_name': b.boatName,
            'owner_name': b.ownerName,
            'boat_class': b.boatClass,
            'phrf_rating': b.phrfRating,
            'is_active': true,
            'is_rc_fleet': false,
          },
        )
        .toList();
    final upserted = await _db
        .from('boats')
        .upsert(rows, onConflict: 'club_id,sail_number')
        .select('id, sail_number');
    final bySail = {
      for (final r in upserted) r['sail_number'] as String: r['id'] as String,
    };
    return _sampleBoats
        .map((b) => bySail['$_demoSailPrefix${b.sailNumber}'] ?? '')
        .toList();
  }

  static Future<void> _insertSampleCheckins(
    String clubId,
    String eventId,
    List<String> boatIds,
    String? uid,
  ) async {
    final now = DateTime.now().toUtc();
    final rows = <Map<String, dynamic>>[];
    for (var i = 0; i < 6 && i < _sampleBoats.length; i++) {
      final boat = _sampleBoats[i];
      final boatId = i < boatIds.length && boatIds[i].isNotEmpty
          ? boatIds[i]
          : null;
      rows.add({
        'club_id': clubId,
        'event_id': eventId,
        'boat_id': ?boatId,
        'sail_number': '$_demoSailPrefix${boat.sailNumber}',
        'boat_name': boat.boatName,
        'skipper_name': boat.ownerName,
        'boat_class': boat.boatClass,
        'checked_in_at': now
            .subtract(Duration(minutes: 30 - i * 5))
            .toIso8601String(),
        'checked_in_by': ?uid,
        'crew_count': 2 + (i % 3),
        'crew_names': ['Crew ${i * 2 + 1}', 'Crew ${i * 2 + 2}'],
        'safety_equipment_verified': true,
        'phrf_rating': boat.phrfRating,
        'notes': '',
        'is_demo': true,
      });
    }
    if (rows.isNotEmpty) {
      await _db.from('boat_checkins').insert(rows);
    }
  }

  /// Reset a demo race back to setup state (keeps event + boats, clears runtime data).
  static Future<void> resetDemoRace(String eventId) async {
    final clubId = await _clubId();
    final uid = _nullableUserId();

    await _db
        .from('race_events')
        .update({
          'session_status': 'setup',
          'course_id': null,
          'course_selected_at': null,
          'race_start_id': null, // race_events has no current_start_id
          'started_at': null,
          'start_method': null,
          'abandoned_at': null,
          'abandoned_reason': null,
          'finalized_at': null,
          'clubspot_ready': false,
          'checkins_closed': false,
          'notes': 'Demo race reset at ${DateTime.now()}',
        })
        .eq('id', eventId)
        .eq('club_id', clubId);

    await _db.from('finish_records').delete().eq('event_id', eventId);
    await _db.from('race_starts').delete().eq('event_id', eventId);
    await _db.from('boat_checkins').delete().eq('event_id', eventId);
    await _db.from('fleet_broadcasts').delete().eq('event_id', eventId);
    // The last run's simulated tracks, so the next run starts clean.
    await _db.from('live_positions').delete().eq('event_id', eventId);
    await _db.from('track_points').delete().eq('event_id', eventId);

    final boatIds = await _ensureDemoBoats(clubId);
    await _insertSampleCheckins(clubId, eventId, boatIds, uid);
  }

  /// Clean up all demo data for this club.
  static Future<void> cleanupDemoData() async {
    final clubId = await _clubId();

    // Deleting demo race_events cascades to race_starts, boat_checkins,
    // finish_records, fleet_broadcasts, live_positions, track_points.
    await _db
        .from('race_events')
        .delete()
        .eq('club_id', clubId)
        .eq('is_demo', true);

    await _db
        .from('boats')
        .delete()
        .eq('club_id', clubId)
        .like('sail_number', '$_demoSailPrefix%');
  }
}

class _SampleBoat {
  const _SampleBoat(
    this.boatClass,
    this.sailNumber,
    this.boatName,
    this.ownerName,
    this.phrfRating,
  );
  final String boatClass;
  final String sailNumber;
  final String boatName;
  final String ownerName;
  final int? phrfRating;
}
