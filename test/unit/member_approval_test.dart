import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/auth/data/models/member.dart';
import 'package:mpyc_raceday/features/auth/data/supabase_auth_repository.dart';
import 'package:mpyc_raceday/features/auth/presentation/club_accounts.dart';
import 'package:raceday_domain/data.dart' as d;

void main() {
  const user = d.AuthUser(id: 'test', email: 'test@example.invalid');
  test('only approval drafts default to Member', () {
    expect(ClubAuthRepository.toMember(user, null, []), isNull);
    expect(approvalRoles([]), {'member'});
    expect(approvalRoles(['crew']), {'crew'});
    expect(approvalRoles(['member', 'skipper']), {'member', 'skipper'});
  });

  test('Member round trips without crew or dashboard privileges', () {
    final member = ClubAuthRepository.toMember(user, null, ['member'])!;
    expect(member.roles, [MemberRole.member]);
    expect(member.canAccessWebDashboard, isFalse);
    expect(member.isSkipperOrAbove, isFalse);
    expect(member.toJson()['roles'], ['member']);
    expect(d.RoleSet({d.AppRole.member}).isViewer, isTrue);
  });
}
