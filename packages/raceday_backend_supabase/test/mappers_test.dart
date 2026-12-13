import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:raceday_backend_supabase/raceday_backend_supabase.dart';
import 'package:raceday_backend_supabase/src/mappers.dart';
import 'package:raceday_backend_supabase/src/rows.dart';
import 'package:raceday_domain/data.dart';
import 'package:supabase/supabase.dart';
import 'package:test/test.dart';

void main() {
  group('row helpers', () {
    test('date and time round trip', () {
      expect(dateStr(date('2026-06-03')), '2026-06-03');
      expect(timeMin('18:30:00'), 1110);
      expect(timeStr(1110), '18:30:00');
    });

    test('withoutEmptyId drops blank ids only', () {
      expect(withoutEmptyId({'id': '', 'a': null}), {'a': null});
      expect(withoutEmptyId({'id': 'x'}), {'id': 'x'});
    });

    test('numeric columns arrive as strings or numbers', () {
      expect(dbl('12.50'), 12.5);
      expect(dbl(3), 3.0);
      expect(integer('7'), 7);
    });
  });

  test('replays load chronological points beyond one REST page', () async {
    final first = DateTime.utc(2026, 12, 2, 21);
    final offsets = <int>[];
    final db = SupabaseClient(
      'https://local.example.invalid',
      'test-key',
      httpClient: MockClient((request) async {
        final params = request.url.queryParameters;
        expect(params['order'], contains('recorded_at.asc'));
        expect(params['order'], contains('id.asc'));
        final offset = int.parse(params['offset'] ?? '0');
        offsets.add(offset);
        final points = <Map<String, Object>>[
          for (var i = offset; i < offset + 500 && i < 501; i++)
            {
              'lat': 36.61,
              'lon': -121.88,
              'recorded_at': first
                  .add(Duration(seconds: 20 * i))
                  .toIso8601String(),
            },
        ];
        return http.Response(
          jsonEncode(points),
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    addTearDown(db.dispose);
    final points = await SupabaseTrackingRepository(
      db,
    ).getTrack('race', 'boat');
    expect(offsets, [0, 500]);
    expect(points.length, 501);
    expect(points.first.recordedAt.isAtSameMomentAs(first), isTrue);
    expect(points.last.recordedAt.difference(first).inSeconds, 10000);
  });

  test('live positions are read from a realtime broadcast message', () {
    final row = {
      'event_id': 'e1',
      'boat_key': 'DEMO_101',
      'lat': 36.6,
      'lon': -121.9,
      'sail_number': 'DEMO-101',
    };
    // What realtime_client hands the onBroadcast callback.
    final p = SupabaseTrackingRepository.positionFromBroadcast({
      'event': 'pos',
      'type': 'broadcast',
      'payload': row,
    });
    expect(p!.boatKey, 'DEMO_101');
    expect(p.lat, 36.6);
    expect(SupabaseTrackingRepository.positionFromBroadcast(row)!.eventId, 'e1');
    expect(
      SupabaseTrackingRepository.positionFromBroadcast({'event': 'pos'}),
      isNull,
    );
  });

  test('course legs survive a row round trip', () {
    const course = Course(
      id: 'c1',
      clubId: 'club',
      courseNumber: '12',
      name: 'Windward',
      distanceNm: 3.4,
      finishType: FinishType.clubMark,
      finishMarkId: 'm9',
      legs: [
        CourseLeg(order: 0, markCode: '1', rounding: Rounding.port),
        CourseLeg(order: 1, markCode: 'X', rounding: Rounding.starboard),
      ],
    );
    final row = courseToRow(course);
    // jsonb comes back decoded, so go through JSON like PostgREST would.
    final back = courseFromRow(jsonDecode(jsonEncode(row)) as Row);
    expect(back.legs.map((l) => '${l.markCode}${l.rounding.name}'), [
      '1port',
      'Xstarboard',
    ]);
    expect(back.finishType, FinishType.clubMark);
    expect(back.distanceNm, 3.4);
  });

  test('race event keeps calendar date and minutes start time', () {
    final e = RaceEvent(
      id: '',
      clubId: 'club',
      name: 'Wednesday Night',
      eventDate: DateTime(2026, 6, 3),
      startTime: 18 * 60 + 25,
      fleetCourses: const {
        'PHRF A': FleetCourse(courseId: 'c1', multiplier: 2),
      },
    );
    final row = raceEventToRow(e);
    expect(row.containsKey('id'), isFalse);
    expect(row['event_date'], '2026-06-03');
    expect(row['start_time'], '18:25:00');
    final back = raceEventFromRow(
      jsonDecode(jsonEncode({...row, 'id': 'e1'})) as Row,
    );
    expect(back.startTime, 1105);
    expect(back.fleetCourses['PHRF A']?.multiplier, 2);
  });

  test('finish record score codes map to the Postgres enum', () {
    for (final code in ScoreCode.values) {
      final row = finishToRow(
        FinishRecord(
          id: 'f',
          clubId: 'c',
          eventId: 'e',
          sailNumber: '1',
          code: code,
        ),
      );
      expect(row['score_code'], code.name);
      expect(scoreCodeFrom(row['score_code'] as String), code);
    }
  });

  test('check-in save upserts on (event_id, sail_number)', () async {
    late http.Request seen;
    final client = SupabaseClient(
      'http://localhost:54321',
      'anon',
      httpClient: MockClient((req) async {
        seen = req;
        return http.Response(
          jsonEncode({'id': 'new-id'}),
          201,
          headers: {'content-type': 'application/json'},
          request: req,
        );
      }),
    );
    final repo = SupabaseCheckinRepository(client);
    final id = await repo.saveCheckin(
      const BoatCheckin(
        id: '',
        clubId: 'club',
        eventId: 'e1',
        sailNumber: '42',
      ),
    );
    expect(id, 'new-id');
    expect(seen.method, 'POST');
    expect(seen.url.path, '/rest/v1/boat_checkins');
    expect(seen.url.queryParameters['on_conflict'], 'event_id,sail_number');
    expect(seen.headers['Prefer'], contains('resolution=merge-duplicates'));
    final body = jsonDecode(seen.body) as Map;
    expect(body['sail_number'], '42');
    expect(body.containsKey('id'), isFalse);
    await client.dispose();
  });

  test('viewer feed reads the delayed_positions RPC', () async {
    late http.Request seen;
    final client = SupabaseClient(
      'http://localhost:54321',
      'anon',
      httpClient: MockClient((req) async {
        seen = req;
        return http.Response(
          jsonEncode([
            {
              'boat_key': '42',
              'sail_number': '42',
              'boat_name': 'Answer',
              'lat': 36.6,
              'lon': -121.9,
              'recorded_at': '2026-06-03T18:40:00Z',
            },
          ]),
          200,
          headers: {'content-type': 'application/json'},
          request: req,
        );
      }),
    );
    final first = await SupabaseTrackingRepository(
      client,
    ).watchDelayedPositions('e1').first;
    expect(seen.url.path, '/rest/v1/rpc/delayed_positions');
    expect(jsonDecode(seen.body), {'p_event': 'e1'});
    expect(first.single.boatName, 'Answer');
    expect(
      first.single.updatedAt!.isAtSameMomentAs(DateTime.utc(2026, 6, 3, 18, 40)),
      isTrue,
    );
    expect(first.single.updatedAt!.isUtc, isFalse); // shown in local time
    await client.dispose();
  });
}
