import 'member.dart';

abstract interface class MemberRepository {
  Stream<List<Member>> watchMembers(String clubId, {bool activeOnly = false});
  Future<Member?> getMember(String memberId);

  /// The signed-in user's roster record in [clubId], if linked.
  Stream<Member?> watchMyMember(String clubId);
  Future<void> updateMyProfile(String clubId, MemberProfileUpdate update);

  /// Admin: create or update a roster entry. Returns its id.
  Future<String> saveMember(Member member);
  Future<void> deleteMember(String memberId);
}
