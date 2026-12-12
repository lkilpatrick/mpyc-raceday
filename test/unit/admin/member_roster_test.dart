import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/admin/data/member_roster.dart';
import 'package:raceday_domain/data.dart';

void main() {
  test('roster map round trips a member and lists roles', () {
    final m = Member(
      id: 'm1',
      clubId: 'c1',
      userId: 'u1',
      firstName: 'Pat',
      lastName: 'Lee',
      email: 'pat@example.org',
      memberTags: const ['rc_qualified'],
      clubspotId: 'cs-9',
      phrfRating: 120,
      emergencyContactName: 'Sam',
      isActive: false,
      lastLoginAt: DateTime.utc(2026, 12, 1),
    );
    final map = memberToMap(m, {AppRole.member, AppRole.webAdmin});
    expect(map['roles'], ['web_admin', 'member']);

    final back = memberFromMap('c1', {...map, 'phrfRating': '130'});
    expect(back.id, 'm1');
    expect(back.userId, 'u1');
    expect(back.clubspotId, 'cs-9');
    expect(back.memberTags, ['rc_qualified']);
    expect(back.phrfRating, 130);
    expect(back.emergencyContactName, 'Sam');
    expect(back.emergencyContactPhone, isNull);
    expect(back.isActive, isFalse);
    expect(back.lastLoginAt, DateTime.utc(2026, 12, 1));
  });

  test('new roster rows have no id and blank fields become null', () {
    final m = memberFromMap('c1', {
      'firstName': 'Ann',
      'lastName': 'Ray',
      'email': ' ',
      'isActive': true,
    });
    expect(m.id, '');
    expect(m.email, isNull);
    expect(m.isActive, isTrue);
  });
}
