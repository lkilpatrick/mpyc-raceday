import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/demo/demo_gps_service.dart';

void main() {
  const marks = {
    '1': (36.611483, -121.876817),
    'X': (36.605517, -121.887083),
    'C': (36.614917, -121.89575),
  };

  group('DemoGpsService.courseWaypoints', () {
    test('Course 1 sails 1 -> X -> 1 without extra laps', () {
      final seq = [
        {'markCode': '1', 'isStart': true},
        {'markCode': 'X'},
        {'markCode': '1', 'isFinish': true},
      ];
      expect(DemoGpsService.courseWaypoints(seq, marks), [
        marks['1'],
        marks['X'],
        marks['1'],
      ]);
    });

    test('a course finishing at X does not sail back to 1', () {
      final seq = [
        {'markCode': '1', 'isStart': true},
        {'markCode': 'C'},
        {'markCode': 'X', 'isFinish': true},
      ];
      expect(DemoGpsService.courseWaypoints(seq, marks).last, marks['X']);
    });

    test('starts at mark 1 when the sequence names no start', () {
      final seq = [
        {'markCode': 'X'},
        {'markCode': 'C'},
      ];
      expect(DemoGpsService.courseWaypoints(seq, marks).first, marks['1']);
    });
  });

  test('advance moves a boat at its real speed', () {
    // 6 knots for 10 minutes is one nautical mile.
    var p = (36.6, -121.9);
    for (var i = 0; i < 200; i++) {
      p = DemoGpsService.advance(p.$1, p.$2, 90, 6);
    }
    final dx = (p.$2 + 121.9) * 111320 * cos(36.6 * pi / 180);
    expect(dx, closeTo(1852, 5));
    expect(p.$1, closeTo(36.6, 1e-9));
  });
}
