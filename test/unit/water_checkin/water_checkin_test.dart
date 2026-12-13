import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/water_checkin/data/water_checkin_service.dart';

void main() {
  group('WaterCheckinService.computeAlertTime', () {
    test('schedules 30 minutes after the first check-in when in the future', () {
      final first = DateTime(2026, 12, 12, 13, 0);
      final now = DateTime(2026, 12, 12, 13, 10);
      expect(
        WaterCheckinService.computeAlertTime(
          firstCheckinAt: first,
          now: now,
        ),
        DateTime(2026, 12, 12, 13, 30),
      );
    });

    test('schedules 30 minutes from now if first check-in + 30m already passed', () {
      final first = DateTime(2026, 12, 12, 12, 0);
      final now = DateTime(2026, 12, 12, 13, 0);
      expect(
        WaterCheckinService.computeAlertTime(
          firstCheckinAt: first,
          now: now,
        ),
        DateTime(2026, 12, 12, 13, 30),
      );
    });
  });

  group('WaterCheckin.fromRow', () {
    test('parses on_water and off_water rows cleanly', () {
      final onWater = WaterCheckin.fromRow({
        'id': 'w1',
        'club_id': 'c1',
        'user_id': 'u1',
        'member_name': 'Luke',
        'boat_name': 'Sea Breeze',
        'sail_number': '107',
        'role': 'skipper',
        'session_date': '2026-12-12',
        'status': 'on_water',
        'checked_in_at': '2026-12-12T20:00:00Z',
        'checked_out_at': null,
      });
      expect(onWater.isOnWater, isTrue);
      expect(onWater.roleLabel, 'Skipper');
      expect(onWater.checkedOutAt, isNull);

      final offWater = WaterCheckin.fromRow({
        'id': 'w2',
        'club_id': 'c1',
        'user_id': 'u2',
        'member_name': 'Alex',
        'role': 'rc',
        'session_date': '2026-12-12',
        'status': 'off_water',
        'checked_in_at': '2026-12-12T20:00:00Z',
        'checked_out_at': '2026-12-12T22:15:00Z',
      });
      expect(offWater.isOnWater, isFalse);
      expect(offWater.roleLabel, 'RC');
      expect(offWater.checkedOutAt, isNotNull);
    });
  });
}
