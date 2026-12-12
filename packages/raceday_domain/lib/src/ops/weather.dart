import 'package:meta/meta.dart';

/// Latest reading from one station (server-written).
@immutable
class StationReading {
  const StationReading({
    required this.stationId,
    this.stationName = '',
    this.stationType,
    this.stationLat,
    this.stationLon,
    this.isPrimary = false,
    this.dirDeg,
    this.speedKts,
    this.gustKts,
    this.tempF,
    this.waterTempF,
    this.humidity,
    this.pressureInHg,
    this.textDescription,
    this.source = 'unknown',
    this.error,
    this.observedAt,
    this.fetchedAt,
  });

  final String stationId;
  final String stationName;
  final String? stationType;
  final double? stationLat;
  final double? stationLon;
  final bool isPrimary;
  final int? dirDeg;
  final double? speedKts;
  final double? gustKts;
  final double? tempF;
  final double? waterTempF;
  final double? humidity;
  final double? pressureInHg;
  final String? textDescription;
  final String source;
  final String? error;
  final DateTime? observedAt;
  final DateTime? fetchedAt;

  bool isStale(DateTime now, {Duration maxAge = const Duration(minutes: 2)}) =>
      fetchedAt == null || now.difference(fetchedAt!) > maxAge;
}

/// RC/manual or polled log entry for an event.
@immutable
class WeatherEntry {
  const WeatherEntry({
    required this.id,
    required this.clubId,
    this.eventId,
    this.observedAt,
    this.source = 'manual',
    this.tag = 'routine',
    this.windSpeedKts,
    this.windGustKts,
    this.windDirectionDeg,
    this.windDirectionLabel,
    this.temperatureF,
    this.humidity,
    this.pressureMb,
    this.visibility,
    this.seaState,
    this.precipitation,
    this.forecastSummary,
    this.notes = '',
    this.loggedBy,
  });

  final String id;
  final String clubId;
  final String? eventId;
  final DateTime? observedAt;
  final String source;
  final String tag;
  final double? windSpeedKts;
  final double? windGustKts;
  final int? windDirectionDeg;
  final String? windDirectionLabel;
  final double? temperatureF;
  final double? humidity;
  final double? pressureMb;
  final String? visibility;
  final String? seaState;
  final String? precipitation;
  final String? forecastSummary;
  final String notes;
  final String? loggedBy;
}

@immutable
class WeatherAlert {
  const WeatherAlert({
    required this.id,
    required this.clubId,
    required this.message,
    this.eventId,
    this.type = 'general',
    this.sent = false,
    this.createdAt,
  });
  final String id;
  final String clubId;
  final String message;
  final String? eventId;
  final String type;
  final bool sent;
  final DateTime? createdAt;
}

abstract interface class WeatherRepository {
  Stream<List<StationReading>> watchStations(String clubId);
  Stream<List<WeatherEntry>> watchEntries(
    String clubId, {
    String? eventId,
    int limit = 200,
  });
  Future<String> saveEntry(WeatherEntry entry);
  Future<void> deleteEntry(String entryId);
  Stream<List<WeatherAlert>> watchAlerts(String clubId, {String? eventId});
  Future<String> addAlert(WeatherAlert alert);
}
