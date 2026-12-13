import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:raceday_domain/data.dart';

import 'app_config.dart';

/// Live station readings from the club Worker's `/api/weather` (MPYC
/// Ambient station, NWS, NOAA CO-OPS, Weather Underground). Replaces the
/// Firestore docs the old every-minute Cloud Function wrote.
class WeatherFeed {
  WeatherFeed({http.Client? client, Uri? endpoint, this.interval = _interval})
    : _client = client ?? http.Client(),
      endpoint = endpoint ?? defaultEndpoint();

  static const _interval = Duration(seconds: 60);

  final http.Client _client;
  final Uri endpoint;
  final Duration interval;

  /// Same origin on the web (the Worker serves the app); the club site
  /// from native apps.
  static Uri defaultEndpoint() {
    if (kIsWeb && Uri.base.scheme.startsWith('http')) {
      return Uri.base.resolve('/api/weather');
    }
    return Uri.parse('${AppConfig.siteUrl}/api/weather');
  }

  /// Raw station maps (Cloud Function field names), primary first.
  Future<List<Map<String, dynamic>>> fetch() async {
    if (AppConfig.localDemo) return _demoStations(DateTime.now().toUtc());
    final res = await _client
        .get(endpoint)
        .timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) {
      throw StateError('Weather feed ${res.statusCode}');
    }
    return parse(res.body);
  }

  /// Station maps from a `/api/weather` body. The primary reading (MPYC's
  /// station, else the best fallback) comes first, flagged `isPrimary`.
  static List<Map<String, dynamic>> parse(String body) {
    final json = jsonDecode(body) as Map<String, dynamic>;
    final stations = [
      for (final s in (json['stations'] as List? ?? const []))
        Map<String, dynamic>.from(s as Map),
    ];
    final primaryId = (json['primary'] as Map?)?['stationId'];
    for (final s in stations) {
      final station = Map<String, dynamic>.from(s['station'] as Map? ?? {});
      station['isPrimary'] = s['stationId'] == primaryId;
      s['station'] = station;
    }
    stations.sort((a, b) {
      final pa = a['stationId'] == primaryId ? 0 : 1;
      final pb = b['stationId'] == primaryId ? 0 : 1;
      if (pa != pb) return pa - pb;
      final da = ((a['station'] as Map)['distanceMi'] as num?) ?? 999;
      final db = ((b['station'] as Map)['distanceMi'] as num?) ?? 999;
      return da.compareTo(db);
    });
    return stations;
  }

  /// Polls [fetch]: emits now, then every [interval]. A failed poll emits
  /// an error but polling continues.
  Stream<List<Map<String, dynamic>>> watch() {
    late StreamController<List<Map<String, dynamic>>> ctrl;
    Timer? timer;
    Future<void> poll() async {
      try {
        final data = await fetch();
        if (!ctrl.isClosed) ctrl.add(data);
      } catch (e, st) {
        if (!ctrl.isClosed) ctrl.addError(e, st);
      }
    }

    ctrl = StreamController(
      onListen: () {
        poll();
        timer = Timer.periodic(interval, (_) => poll());
      },
      onCancel: () async {
        timer?.cancel();
        await ctrl.close();
      },
    );
    return ctrl.stream;
  }

  static StationReading toReading(Map<String, dynamic> m) {
    final st = (m['station'] as Map?) ?? const {};
    double? d(Object? v) => v is num ? v.toDouble() : null;
    return StationReading(
      stationId: m['stationId'] as String? ?? '',
      stationName: st['name'] as String? ?? '',
      stationType: (m['stationType'] ?? st['type']) as String?,
      stationLat: d(st['lat']),
      stationLon: d(st['lon']),
      isPrimary: st['isPrimary'] == true,
      dirDeg: (m['dirDeg'] as num?)?.toInt(),
      speedKts: d(m['speedKts']),
      gustKts: d(m['gustKts']),
      tempF: d(m['tempF']),
      waterTempF: d(m['waterTempF']),
      humidity: d(m['humidity']),
      pressureInHg: d(m['pressureInHg']),
      textDescription: m['textDescription'] as String?,
      source: m['source'] as String? ?? 'unknown',
      error: m['error'] as String?,
      observedAt: DateTime.tryParse('${m['observedAt'] ?? ''}'),
      fetchedAt: DateTime.tryParse('${m['fetchedAt'] ?? ''}'),
    );
  }
}

/// [WeatherRepository] whose station readings come from the Worker feed;
/// logged entries and alerts stay in the database.
class FeedWeatherRepository implements WeatherRepository {
  FeedWeatherRepository(this._inner, this._feed);
  final WeatherRepository _inner;
  final WeatherFeed _feed;

  @override
  Stream<List<StationReading>> watchStations(String clubId) =>
      _feed.watch().map((l) => l.map(WeatherFeed.toReading).toList());

  @override
  Stream<List<WeatherEntry>> watchEntries(
    String clubId, {
    String? eventId,
    int limit = 200,
  }) => _inner.watchEntries(clubId, eventId: eventId, limit: limit);

  @override
  Future<String> saveEntry(WeatherEntry entry) => _inner.saveEntry(entry);

  @override
  Future<void> deleteEntry(String entryId) => _inner.deleteEntry(entryId);

  @override
  Stream<List<WeatherAlert>> watchAlerts(String clubId, {String? eventId}) =>
      _inner.watchAlerts(clubId, eventId: eventId);

  @override
  Future<String> addAlert(WeatherAlert alert) => _inner.addAlert(alert);
}

List<Map<String, dynamic>> _demoStations(DateTime now) {
  final time = now.toIso8601String();
  return [
    for (final (id, name, lat, lon, wind, gust, direction, distance) in const [
      ('harbor', 'Harbor', 36.6053, -121.8885, 11, 15, 270, 0.0),
      ('pier', 'Pier', 36.6090, -121.8910, 12, 16, 280, 0.3),
      ('point', 'Point', 36.6220, -121.9040, 14, 19, 292, 1.4),
    ])
      {
        'stationId': id,
        'station': {
          'id': id,
          'name': 'Demo · $name',
          'lat': lat,
          'lon': lon,
          'distanceMi': distance,
          'isPrimary': id == 'harbor',
        },
        'dirDeg': direction,
        'speedKts': wind,
        'gustKts': gust,
        'speedMph': wind * 1.15078,
        'gustMph': gust * 1.15078,
        'tempF': 58,
        'waterTempF': 55,
        'humidity': 73,
        'pressureInHg': 30.08,
        'source': 'Demo',
        'textDescription': 'Simulated conditions',
        'observedAt': time,
        'fetchedAt': time,
      },
  ];
}
