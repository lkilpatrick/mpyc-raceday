import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../core/backend_providers.dart';
import '../data/models/live_weather.dart';

/// Every station from the club Worker's weather feed, primary first.
/// Errored stations are kept only for the primary and the MPYC Ambient
/// station, so they still show on the map.
final allStationsWeatherProvider = StreamProvider<List<LiveWeather>>((ref) {
  return ref.watch(weatherFeedProvider).watch().map(
    (list) => list
        .where((d) {
          if (d['error'] == null) return true;
          final isPrimary = (d['station'] as Map?)?['isPrimary'] == true;
          return isPrimary || d['stationType'] == 'ambient';
        })
        .map(LiveWeather.fromJson)
        .toList(),
  );
});

/// The club's primary reading: MPYC's own station, else the best
/// fallback the Worker picked.
final liveWeatherProvider = Provider<AsyncValue<LiveWeather?>>((ref) {
  return ref.watch(allStationsWeatherProvider).whenData(
    (list) => list.where((w) => w.station.isPrimary && w.error == null)
        .firstOrNull,
  );
});

final windSpeedUnitProvider = StateProvider<WindSpeedUnit>((ref) {
  return WindSpeedUnit.kts;
});

final distanceUnitProvider = StateProvider<DistanceUnit>((ref) {
  return DistanceUnit.nm;
});
