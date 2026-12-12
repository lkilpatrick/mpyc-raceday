import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:raceday_domain/data.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../core/backend_providers.dart';

/// Roster rows for the admin member table: each `members` row as a map in
/// the page's field names, with the linked account's club roles.
final memberRosterProvider =
    StreamProvider.autoDispose<List<Map<String, dynamic>>>((ref) async* {
      final club = await ref.watch(currentClubProvider.future);
      if (club == null) {
        yield const [];
        return;
      }
      final members = ref.watch(memberRepositoryProvider).watchMembers(club.id);
      final memberships = ref
          .watch(clubRepositoryProvider)
          .watchMemberships(club.id);
      yield* _latest2(members, memberships, (list, roles) {
        final byUser = {for (final m in roles) m.userId: m.roles};
        return [
          for (final m in list) memberToMap(m, byUser[m.userId] ?? const {}),
        ];
      });
    });

final memberRosterActionsProvider = Provider.autoDispose<MemberRosterActions>((
  ref,
) {
  final club = ref.watch(currentClubProvider).value;
  if (club == null) throw StateError('Sign in to a club to manage members');
  return MemberRosterActions(
    clubId: club.id,
    members: ref.watch(memberRepositoryProvider),
    db: ref.watch(supabaseClientProvider),
  );
});

Map<String, dynamic> memberToMap(Member m, Set<AppRole> roles) => {
  'id': m.id,
  'userId': m.userId,
  'firstName': m.firstName,
  'lastName': m.lastName,
  'email': m.email,
  'mobileNumber': m.mobileNumber,
  'memberNumber': m.memberNumber,
  'membershipStatus': m.membershipStatus,
  'membershipCategory': m.membershipCategory,
  'memberTags': m.memberTags,
  'clubspotId': m.clubspotId,
  'signalNumber': m.signalNumber,
  'boatName': m.boatName,
  'sailNumber': m.sailNumber,
  'boatClass': m.boatClass,
  'phrfRating': m.phrfRating,
  'emergencyContact': {
    'name': m.emergencyContactName ?? '',
    'phone': m.emergencyContactPhone ?? '',
  },
  'profilePhotoUrl': m.profilePhotoUrl,
  'boatPhotoUrl': m.boatPhotoUrl,
  'appMode': m.appMode,
  'notificationsEnabled': m.notificationsEnabled,
  'isActive': m.isActive,
  'lastLogin': m.lastLoginAt?.toIso8601String(),
  'lastSyncedAt': m.lastSyncedAt?.toIso8601String(),
  'roles': [for (final r in AppRole.values) if (roles.contains(r)) r.wire],
};

Member memberFromMap(String clubId, Map<String, dynamic> m) {
  String? s(String k) {
    final v = m[k];
    if (v == null) return null;
    final t = '$v'.trim();
    return t.isEmpty ? null : t;
  }

  final ec = m['emergencyContact'];
  final ecMap = ec is Map ? ec : const {};
  String? ecField(String k) {
    final v = '${ecMap[k] ?? ''}'.trim();
    return v.isEmpty ? null : v;
  }

  final phrf = m['phrfRating'];
  return Member(
    id: s('id') ?? '',
    clubId: clubId,
    userId: s('userId'),
    firstName: s('firstName') ?? '',
    lastName: s('lastName') ?? '',
    email: s('email'),
    mobileNumber: s('mobileNumber'),
    memberNumber: s('memberNumber'),
    membershipStatus: s('membershipStatus'),
    membershipCategory: s('membershipCategory'),
    memberTags: [...?(m['memberTags'] as List?)?.map((e) => '$e')],
    clubspotId: s('clubspotId'),
    signalNumber: s('signalNumber'),
    boatName: s('boatName'),
    sailNumber: s('sailNumber'),
    boatClass: s('boatClass'),
    phrfRating: phrf is int ? phrf : int.tryParse('${phrf ?? ''}'),
    emergencyContactName: ecField('name'),
    emergencyContactPhone: ecField('phone'),
    profilePhotoUrl: s('profilePhotoUrl'),
    boatPhotoUrl: s('boatPhotoUrl'),
    appMode: s('appMode'),
    notificationsEnabled: m['notificationsEnabled'] != false,
    isActive: m['isActive'] != false,
    lastSyncedAt: DateTime.tryParse('${m['lastSyncedAt'] ?? ''}'),
    lastLoginAt: DateTime.tryParse('${m['lastLogin'] ?? ''}'),
  );
}

/// Roster writes for web admins. Club roles belong to the linked account
/// (`club_memberships`), so they go through `assign_club_roles`, the same
/// path as account approval; unlinked roster rows can't hold roles.
class MemberRosterActions {
  MemberRosterActions({
    required this.clubId,
    required this.members,
    required this.db,
  });

  final String clubId;
  final MemberRepository members;
  final SupabaseClient db;

  Future<String> save(Map<String, dynamic> member) =>
      members.saveMember(memberFromMap(clubId, member));

  Future<void> setActive(Map<String, dynamic> member, bool active) =>
      save({...member, 'isActive': active});

  Future<void> delete(String memberId) => members.deleteMember(memberId);

  /// Adds or removes [role] for the member's account. Throws [StateError]
  /// when the roster row isn't linked to a signed-up account.
  Future<void> setRole(
    Map<String, dynamic> member,
    String role, {
    required bool add,
  }) async {
    final userId = member['userId'] as String?;
    if (userId == null || userId.isEmpty) {
      throw StateError(
        '${member['firstName'] ?? ''} ${member['lastName'] ?? ''} has no '
                'app account yet'
            .trim(),
      );
    }
    final roles = {...?(member['roles'] as List?)?.cast<String>()};
    add ? roles.add(role) : roles.remove(role);
    await db.rpc(
      'assign_club_roles',
      params: {'p_club': clubId, 'p_user': userId, 'p_roles': roles.toList()},
    );
  }
}

Stream<R> _latest2<A, B, R>(
  Stream<A> a,
  Stream<B> b,
  R Function(A, B) combine,
) {
  final ctrl = StreamController<R>();
  StreamSubscription<A>? sa;
  StreamSubscription<B>? sb;
  (A,)? va;
  (B,)? vb;
  void emit() {
    if (va != null && vb != null) ctrl.add(combine(va!.$1, vb!.$1));
  }

  ctrl
    ..onListen = () {
      sa = a.listen((v) {
        va = (v,);
        emit();
      }, onError: ctrl.addError);
      sb = b.listen((v) {
        vb = (v,);
        emit();
      }, onError: ctrl.addError);
    }
    ..onCancel = () async {
      await sa?.cancel();
      await sb?.cancel();
      await ctrl.close();
    };
  return ctrl.stream;
}
