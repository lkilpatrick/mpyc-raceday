import 'package:http/http.dart' as http;
import 'package:mpyc_raceday/core/app_config.dart';
import 'package:mpyc_raceday/features/auth/data/models/member.dart';
import 'package:mpyc_raceday/features/auth/domain/auth_repository.dart';
import 'package:raceday_domain/data.dart' as d;
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

class ClubAuthRepository implements AuthRepository {
  ClubAuthRepository(this.db, this.auth, this.members);
  final SupabaseClient db;
  final d.AuthService auth;
  final d.MemberRepository members;

  @override
  Stream<d.AuthUser?> authStateChanges() async* {
    yield auth.currentUser;
    yield* auth.authStateChanges();
  }

  @override
  Stream<Member?> streamCurrentUser() => authStateChanges().asyncMap(
    (user) => user == null ? null : getCurrentUser(),
  );

  @override
  Future<Member?> getCurrentUser() async {
    final user = auth.currentUser;
    if (user == null) return null;
    await db.rpc('claim_initial_admin', params: {'p_slug': AppConfig.clubSlug});
    final rows = await db.rpc('my_memberships') as List;
    final row = rows.where((r) => r['slug'] == AppConfig.clubSlug).firstOrNull;
    if (row == null || auth.currentUser?.id != user.id) return null;
    final club = row['club_id'] as String;
    final roster = await members.watchMyMember(club).first;
    if (auth.currentUser?.id != user.id) return null;
    return toMember(user, roster, (row['roles'] as List).cast<String>());
  }

  static Member? toMember(
    d.AuthUser user,
    d.Member? record,
    List<String> roles,
  ) {
    if (record != null && (!record.isActive || record.userId != user.id)) {
      return null;
    }
    final assigned = roles
        .map(d.AppRole.fromWire)
        .nonNulls
        .map((role) => MemberRole.values.byName(role.name))
        .toList();
    if (assigned.isEmpty) return null;
    return Member(
      id: record?.id ?? user.id,
      firstName:
          record == null ||
              record.displayName == record.email ||
              record.displayName.isEmpty
          ? user.email?.split('@').first ?? 'Member'
          : record.firstName,
      lastName: record?.lastName ?? '',
      email: user.email ?? '',
      mobileNumber: record?.mobileNumber ?? '',
      memberNumber: record?.memberNumber ?? '',
      membershipStatus: record?.membershipStatus ?? '',
      membershipCategory: record?.membershipCategory ?? '',
      memberTags: record?.memberTags ?? const [],
      clubspotId: record?.clubspotId ?? '',
      roles: assigned,
      lastSynced:
          record?.lastSyncedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
      emergencyContact: EmergencyContact(
        name: record?.emergencyContactName ?? '',
        phone: record?.emergencyContactPhone ?? '',
      ),
      profilePhotoUrl: record?.profilePhotoUrl,
      signalNumber: record?.signalNumber,
      boatName: record?.boatName,
      boatClass: record?.boatClass,
      sailNumber: record?.sailNumber,
      phrfRating: record?.phrfRating,
      lastLogin: record?.lastLoginAt,
    );
  }

  @override
  Future<Member> signInWithEmail(String email, String password) async {
    await auth.signInWithPassword(email, password);
    return await getCurrentUser() ?? (throw StateError('Club access pending'));
  }

  @override
  Future<({String maskedEmail, String memberId})> sendVerificationCode(
    String email,
  ) async {
    await auth.sendEmailCode(email);
    return (maskedEmail: email, memberId: email);
  }

  @override
  Future<Member> verifyCode(String email, String code) async {
    await auth.verifyEmailCode(email, code);
    return await getCurrentUser() ?? (throw StateError('Club access pending'));
  }

  @override
  Future<void> sendPasswordReset(String email) => db.auth.resetPasswordForEmail(
    email,
    redirectTo: '${AppConfig.authOrigin}/?recovery=1',
  );

  @override
  Future<void> updatePassword(
    String currentPassword,
    String newPassword,
  ) async {
    final user = auth.currentUser;
    if (user?.email == null) throw StateError('Sign in again');
    final confirmed = await auth.signInWithPassword(
      user!.email!,
      currentPassword,
    );
    if (confirmed.id != user.id || auth.currentUser?.id != user.id) {
      throw StateError('Session changed');
    }
    await auth.updatePassword(newPassword);
  }

  @override
  Future<void> signOut() => auth.signOut();

  @override
  Future<void> deleteAccount() async {
    var session = db.auth.currentSession;
    if (session == null) {
      throw StateError('Sign in again to delete your account.');
    }
    if (session.isExpired) {
      final refreshed = await db.auth.refreshSession();
      session = refreshed.session;
    }
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      throw StateError('Sign in again to delete your account.');
    }

    final uri = Uri.parse(AppConfig.authOrigin).resolve('/api/account/delete');
    final response = await http
        .post(
          uri,
          headers: {
            'Authorization': 'Bearer $token',
            'Content-Type': 'application/json',
          },
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode != 200) {
      throw StateError(
        'Nothing was deleted (error ${response.statusCode}). '
        'Try again or contact your club.',
      );
    }
    try {
      await auth.signOut();
    } catch (_) {
      // The account is already deleted server-side; clear local session best-effort.
    }
  }

  Future<void> _save(d.MemberProfileUpdate update) async {
    final rows = await db.rpc('my_memberships') as List;
    final row = rows.singleWhere((r) => r['slug'] == AppConfig.clubSlug);
    await members.updateMyProfile(row['club_id'] as String, update);
  }

  @override
  Future<void> updateEmergencyContact(EmergencyContact contact) => _save(
    d.MemberProfileUpdate(
      emergencyContactName: contact.name,
      emergencyContactPhone: contact.phone,
    ),
  );

  @override
  Future<void> updateNotificationPreferences(bool enabled) =>
      _save(d.MemberProfileUpdate(notificationsEnabled: enabled));
}
