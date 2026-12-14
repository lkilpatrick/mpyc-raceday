import 'dart:async';

import 'package:raceday_domain/data.dart' as d;

import '../models/weather_models.dart';
import 'noaa_weather_service.dart';
import 'openweather_service.dart';

class WeatherPollingService {
  WeatherPollingService({
    required this.noaaService,
    required this.openWeatherService,
    required this.clubId,
    required this.weather,
    this.userId,
  });

  final NoaaWeatherService noaaService;
  final OpenWeatherService openWeatherService;
  final String clubId;
  final d.WeatherRepository weather;

  /// Signed-in user, recorded as `logged_by` on entries they create.
  final String? userId;

  Timer? _pollTimer;
  String? _activeEventId;
  bool get isLogging => _pollTimer != null && _activeEventId != null;
  String? get activeEventId => _activeEventId;

  /// Start polling for an active event. Polls every 5 minutes.
  void startPolling(String eventId) {
    stopPolling();
    _activeEventId = eventId;
    // Immediate first poll
    _poll();
    _pollTimer = Timer.periodic(const Duration(minutes: 5), (_) => _poll());
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _activeEventId = null;
  }

  /// Tag the next entry with a special marker.
  Future<void> logTaggedEntry(WeatherEntryTag tag) async {
    if (_activeEventId == null) return;
    final entry = await _fetchMerged();
    if (entry != null) {
      await _save(entry.copyWith(tag: tag));
    }
  }

  /// Save a manual entry.
  Future<void> saveManualEntry(WeatherEntry entry) async {
    await _save(entry);
  }

  /// Get all entries for an event.
  Stream<List<WeatherEntry>> watchEntries(String eventId) {
    return weather
        .watchEntries(clubId, eventId: eventId, limit: 1000)
        .map(
          (list) =>
              list.map(fromDomain).toList()
                ..sort((a, b) => a.timestamp.compareTo(b.timestamp)),
        );
  }

  /// Get all entries across all events for analytics.
  Future<List<WeatherEntry>> getAllEntries() async {
    final list = await weather.watchEntries(clubId, limit: 5000).first;
    return list.map(fromDomain).toList()
      ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
  }

  Future<void> _poll() async {
    if (_activeEventId == null) return;
    final entry = await _fetchMerged();
    if (entry != null) {
      await _save(entry);
    }
  }

  /// Fetch from both sources and merge. Prefer NOAA for marine data.
  Future<WeatherEntry?> _fetchMerged() async {
    final noaa =
        await noaaService.fetchCurrentConditions(eventId: _activeEventId ?? '');
    final ow = await openWeatherService.fetchCurrentWeather(
        eventId: _activeEventId ?? '');

    if (noaa == null && ow == null) return null;

    // Prefer NOAA wind data (marine-grade), fill gaps from OpenWeather
    return WeatherEntry(
      id: '',
      eventId: _activeEventId ?? '',
      timestamp: DateTime.now(),
      source: WeatherSource.merged,
      windSpeedKts: noaa?.windSpeedKts ?? ow?.windSpeedKts ?? 0,
      windGustKts: noaa?.windGustKts ?? ow?.windGustKts,
      windDirectionDeg:
          noaa?.windDirectionDeg ?? ow?.windDirectionDeg ?? 0,
      windDirectionLabel:
          noaa?.windDirectionLabel ?? ow?.windDirectionLabel ?? '',
      temperatureF: noaa?.temperatureF ?? ow?.temperatureF,
      humidity: noaa?.humidity ?? ow?.humidity,
      pressureMb: noaa?.pressureMb ?? ow?.pressureMb,
      visibility: noaa?.visibility ?? ow?.visibility,
      forecastSummary: ow?.forecastSummary,
    );
  }

  Future<void> _save(WeatherEntry entry) async {
    await weather.saveEntry(toDomain(entry));
  }

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );

  static String _snake(String camel) => camel.replaceAllMapped(
    RegExp('[A-Z]'),
    (m) => '_${m[0]!.toLowerCase()}',
  );

  static String _camel(String snake) =>
      snake.replaceAllMapped(RegExp('_([a-z])'), (m) => m[1]!.toUpperCase());

  d.WeatherEntry toDomain(WeatherEntry e) {
    final by = e.loggedBy ?? userId;
    return d.WeatherEntry(
      id: e.id,
      clubId: clubId,
      eventId: _uuid.hasMatch(e.eventId) ? e.eventId : null,
      observedAt: e.timestamp,
      source: e.source == WeatherSource.openWeather
          ? 'openweather'
          : e.source.name,
      tag: _snake(e.tag.name),
      windSpeedKts: e.windSpeedKts,
      windGustKts: e.windGustKts,
      windDirectionDeg: e.windDirectionDeg.round(),
      windDirectionLabel: e.windDirectionLabel,
      temperatureF: e.temperatureF,
      humidity: e.humidity,
      pressureMb: e.pressureMb,
      visibility: e.visibility,
      seaState: e.seaState?.name,
      forecastSummary: e.forecastSummary,
      notes: e.notes,
      loggedBy: by != null && _uuid.hasMatch(by) ? by : null,
    );
  }

  static WeatherEntry fromDomain(d.WeatherEntry e) => WeatherEntry(
    id: e.id,
    eventId: e.eventId ?? '',
    timestamp: e.observedAt ?? DateTime.now(),
    source: switch (e.source) {
      'openweather' => WeatherSource.openWeather,
      'noaa' => WeatherSource.noaa,
      'manual' => WeatherSource.manual,
      'station' => WeatherSource.station,
      _ => WeatherSource.merged,
    },
    tag: WeatherEntryTag.values.firstWhere(
      (t) => t.name == _camel(e.tag),
      orElse: () => WeatherEntryTag.routine,
    ),
    windSpeedKts: e.windSpeedKts ?? 0,
    windGustKts: e.windGustKts,
    windDirectionDeg: (e.windDirectionDeg ?? 0).toDouble(),
    windDirectionLabel: e.windDirectionLabel ?? '',
    temperatureF: e.temperatureF,
    humidity: e.humidity,
    pressureMb: e.pressureMb,
    visibility: e.visibility,
    seaState: e.seaState == null
        ? null
        : SeaState.values.firstWhere(
            (s) => s.name == e.seaState,
            orElse: () => SeaState.moderate,
          ),
    forecastSummary: e.forecastSummary,
    notes: e.notes,
    loggedBy: e.loggedBy,
  );
}
