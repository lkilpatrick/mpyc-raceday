import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mpyc_raceday/core/weather_feed.dart';
import 'package:mpyc_raceday/features/weather/data/models/live_weather.dart';

const _body = {
  'fetchedAt': '2026-12-12T22:00:00.000Z',
  'primary': {'stationId': 'KMRY'},
  'stations': [
    {
      'stationId': 'MPYC_AMBIENT',
      'error': 'All AmbientWeather fetch strategies failed',
      'stationType': 'ambient',
      'station': {
        'id': 'MPYC_AMBIENT',
        'name': 'MPYC Weather Station',
        'lat': 36.6,
        'lon': -121.89,
        'distanceMi': 0,
        'isPrimary': true,
        'type': 'ambient',
      },
    },
    {
      'stationId': 'KCAMONTE115',
      'speedKts': 6.5,
      'dirDeg': 280,
      'observedAt': '2026-12-12T21:58:00.000Z',
      'fetchedAt': '2026-12-12T22:00:00.000Z',
      'source': 'wunderground',
      'station': {
        'name': 'MPYC',
        'lat': 36.601,
        'lon': -121.891,
        'distanceMi': 0.6,
        'type': 'wunderground',
      },
    },
    {
      'stationId': 'KMRY',
      'speedKts': 8.0,
      'gustKts': 12.0,
      'dirDeg': 300,
      'tempF': 58.0,
      'observedAt': '2026-12-12T21:56:00.000Z',
      'fetchedAt': '2026-12-12T22:00:00.000Z',
      'source': 'noaa',
      'station': {
        'name': 'Monterey Regional Airport',
        'lat': 36.59,
        'lon': -121.85,
        'distanceMi': 2.7,
        'type': 'nws',
      },
    },
  ],
};

void main() {
  test(
    'primary first, then by distance; only the picked station is primary',
    () {
      final list = WeatherFeed.parse(jsonEncode(_body));
      expect(list.map((s) => s['stationId']), [
        'KMRY',
        'MPYC_AMBIENT',
        'KCAMONTE115',
      ]);
      expect(
        list
            .where((s) => (s['station'] as Map)['isPrimary'] == true)
            .single['stationId'],
        'KMRY',
      );
    },
  );

  test('readings and LiveWeather map the feed', () async {
    final feed = WeatherFeed(
      client: MockClient((_) async => http.Response(jsonEncode(_body), 200)),
      endpoint: Uri.parse('https://club.test/api/weather'),
    );
    final list = await feed.fetch();
    final primary = WeatherFeed.toReading(list.first);
    expect(primary.isPrimary, isTrue);
    expect(primary.speedKts, 8);
    expect(primary.stationName, 'Monterey Regional Airport');
    expect(primary.observedAt, DateTime.utc(2026, 12, 12, 21, 56));

    final live = LiveWeather.fromJson(list.first);
    expect(live.gustKts, 12);
    expect(live.station.isPrimary, isTrue);
    expect(live.fetchedAt, DateTime.utc(2026, 12, 12, 22));
  });

  test('a failed poll surfaces an error', () async {
    final feed = WeatherFeed(
      client: MockClient((_) async => http.Response('nope', 503)),
      endpoint: Uri.parse('https://club.test/api/weather'),
    );
    expect(feed.fetch(), throwsStateError);
  });
}
