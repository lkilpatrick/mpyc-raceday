import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mpyc_raceday/features/app_mode/application/mode_access.dart';
import 'package:mpyc_raceday/features/app_mode/data/app_mode.dart';
import 'package:mpyc_raceday/features/auth/data/auth_providers.dart';
import 'package:mpyc_raceday/features/auth/data/models/member.dart';
import 'package:mpyc_raceday/features/auth/domain/auth_repository.dart';
import 'package:mpyc_raceday/features/auth/presentation/mobile/profile_screen.dart';

class _RecordingAuthRepository extends AuthRepository {
  bool deleted = false;
  bool signedOut = false;

  @override
  Future<void> deleteAccount() async {
    deleted = true;
  }

  @override
  Future<void> signOut() async {
    signedOut = true;
  }

  @override
  Future<({String maskedEmail, String memberId})> sendVerificationCode(
    String memberNumber,
  ) => Future.error(UnimplementedError());

  @override
  Future<Member> verifyCode(String memberId, String code) =>
      Future.error(UnimplementedError());

  @override
  Future<Member> signInWithEmail(String email, String password) =>
      Future.error(UnimplementedError());

  @override
  Future<void> sendPasswordReset(String email) =>
      Future.error(UnimplementedError());

  @override
  Future<void> updatePassword(String currentPassword, String newPassword) =>
      Future.error(UnimplementedError());

  @override
  Future<Member?> getCurrentUser() async => null;

  @override
  Stream<Member?> streamCurrentUser() => const Stream.empty();

  @override
  Stream<Object?> authStateChanges() => const Stream.empty();

  @override
  Future<void> updateEmergencyContact(EmergencyContact contact) async {}

  @override
  Future<void> updateNotificationPreferences(bool enabled) async {}
}

void main() {
  testWidgets(
    'Profile hides Member Portal by default, shows Privacy/Support, and deletes account on DELETE confirmation',
    (tester) async {
      final repo = _RecordingAuthRepository();
      final member = Member(
        id: 'm1',
        firstName: 'App',
        lastName: 'Reviewer',
        email: 'reviewer@mpyc-raceday.app',
        mobileNumber: '',
        memberNumber: '900',
        membershipStatus: 'active',
        membershipCategory: 'regular',
        memberTags: const [],
        clubspotId: '',
        roles: const [
          MemberRole.webAdmin,
          MemberRole.rcChair,
          MemberRole.skipper,
          MemberRole.crew,
          MemberRole.member,
        ],
        lastSynced: DateTime(2026, 12, 13),
        emergencyContact: const EmergencyContact(name: 'Harbor', phone: '555'),
      );

      final router = GoRouter(
        routes: [
          GoRoute(path: '/', builder: (_, _) => const ProfileScreen()),
          GoRoute(
            path: '/login',
            builder: (_, _) => const Scaffold(body: Text('Signed Out View')),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(repo),
            currentUserProvider.overrideWith((_) => Stream.value(member)),
            effectiveAppModeProvider.overrideWithValue(AppMode.raceCommittee),
            allowedAppModesProvider.overrideWithValue(AppMode.values.toSet()),
          ],
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();

      // Open Member Portal is hidden while Clubspot is not turned on
      expect(find.text('Open Member Portal'), findsNothing);

      // Privacy & Support links are visible
      await tester.scrollUntilVisible(find.text('Privacy Policy'), 250);
      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(find.text('Help & Support'), findsOneWidget);

      // Delete Account flow requires typing DELETE before confirmation activates
      await tester.scrollUntilVisible(find.text('Delete Account'), 250);
      await tester.tap(find.text('Delete Account'));
      await tester.pumpAndSettle();

      // Big, explicit warning: permanent, and an admin must recreate the account
      expect(find.text('This is permanent and cannot be undone.'), findsOneWidget);
      expect(
        find.textContaining('A club admin will need to recreate your account'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.warning_amber_rounded), findsOneWidget);

      // Backing out deletes nothing
      await tester.tap(find.text('Keep my account'));
      await tester.pumpAndSettle();
      expect(repo.deleted, isFalse);
      expect(find.text('This is permanent and cannot be undone.'), findsNothing);

      await tester.tap(find.text('Delete Account'));
      await tester.pumpAndSettle();

      final deleteBtnFinder = find.widgetWithText(
        FilledButton,
        'Delete Forever',
      );
      expect(tester.widget<FilledButton>(deleteBtnFinder).onPressed, isNull);

      // A near miss does not unlock the button
      await tester.enterText(find.byType(TextField), 'DELET');
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(deleteBtnFinder).onPressed, isNull);

      await tester.enterText(find.byType(TextField), 'DELETE');
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(deleteBtnFinder).onPressed,
        isNotNull,
      );

      await tester.tap(deleteBtnFinder);
      await tester.pumpAndSettle();

      expect(repo.deleted, isTrue);
      expect(find.text('Signed Out View'), findsOneWidget);
    },
  );
}
