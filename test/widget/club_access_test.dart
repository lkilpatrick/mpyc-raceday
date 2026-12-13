import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/backend_providers.dart' as backend;
import 'package:mpyc_raceday/features/auth/data/auth_providers.dart';
import 'package:mpyc_raceday/features/auth/data/supabase_auth_repository.dart';
import 'package:mpyc_raceday/features/auth/presentation/club_access.dart';
import 'package:raceday_domain/data.dart' as d;

const user = d.AuthUser(id: 'test', email: 'test@example.invalid');

class _RecoveryAuth extends Fake implements d.AuthService {
  @override
  d.AuthUser? currentUser = user;
  int updates = 0;
  @override
  Future<void> updatePassword(String newPassword) async {
    updates++;
  }
}

void main() {
  testWidgets('test device signs into simulation only', (tester) async {
    const device = d.AuthUser(id: 'sim', testDevice: 11);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backend.authUserProvider.overrideWith((ref) => Stream.value(device)),
          currentUserProvider.overrideWith(
            (ref) => throw StateError('Must not look up membership'),
          ),
        ],
        child: const ClubAccess(child: Text('private')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Device 11 / RC start boat'), findsOneWidget);
    expect(find.text('Open simulated race'), findsOneWidget);
    expect(find.text('private'), findsNothing);
  });

  testWidgets(
    'expired callback bypasses stalled session and offers another link',
    (tester) async {
      final entry = await RecoveryEntry.resolve(
        Uri.parse(
          'https://club.example/?error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid+or+has+expired&recovery=1',
        ),
        (_) async => fail('An error callback cannot be exchanged'),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backend.authUserProvider.overrideWith(
              (ref) => const Stream.empty(),
            ),
          ],
          child: ClubAccess(recovery: entry, child: const Text('private')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('invalid or has expired'), findsOneWidget);
      expect(find.text('Send reset link'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Save new password'), findsNothing);
      expect(find.text('private'), findsNothing);
    },
  );

  test(
    'ordinary, explicit reset, missing and rejected callbacks stay separate',
    () async {
      Future<RecoveryEntry?> visit(String params) => RecoveryEntry.resolve(
        Uri.parse('https://club.example/?$params'),
        (_) async => null,
      );
      expect(await visit(''), isNull);
      expect((await visit('reset=1'))!.message, isNull);
      expect(await visit('recovery=1'), RecoveryEntry.invalid);
      expect(await visit('recovery=1&code=wrong'), RecoveryEntry.invalid);
      expect(
        await visit('error=access_denied&recovery=1&code=x'),
        RecoveryEntry.invalid,
      );
    },
  );

  testWidgets('verified callback allows password update before club approval', (
    tester,
  ) async {
    final auth = _RecoveryAuth();
    final entry = await RecoveryEntry.resolve(
      Uri.parse('https://club.example/?recovery=1&code=test'),
      (code) async => code == 'test' ? user.id : null,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backend.authServiceProvider.overrideWithValue(auth),
          backend.authUserProvider.overrideWith((ref) => Stream.value(user)),
          currentUserProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: ClubAccess(recovery: entry, child: const Text('private')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Save new password'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'test-password');
    await tester.tap(find.text('Save new password'));
    await tester.pumpAndSettle();
    expect(auth.updates, 1);
    expect(find.text('Check access'), findsOneWidget);
  });

  testWidgets('another session cannot use the verified callback', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backend.authServiceProvider.overrideWithValue(_RecoveryAuth()),
        ],
        child: const ClubAccess(
          recovery: RecoveryEntry.verified('someone-else'),
          child: Text('private'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Send reset link'), findsOneWidget);
    expect(find.text('Save new password'), findsNothing);
  });

  test('only active matching users with recognized roles get access', () {
    expect(ClubAuthRepository.toMember(user, null, []), isNull);
    expect(ClubAuthRepository.toMember(user, null, ['invalid']), isNull);
    expect(
      ClubAuthRepository.toMember(
        user,
        const d.Member(id: 'm', clubId: 'c', userId: 'other'),
        ['web_admin'],
      ),
      isNull,
    );
    expect(
      ClubAuthRepository.toMember(
        user,
        const d.Member(id: 'm', clubId: 'c', userId: 'test', isActive: false),
        ['web_admin'],
      ),
      isNull,
    );
    expect(
      ClubAuthRepository.toMember(user, null, ['crew'])!.canAccessWebDashboard,
      isFalse,
    );
    expect(
      ClubAuthRepository.toMember(user, null, ['web_admin'])!.isWebAdmin,
      isTrue,
    );
  });
  testWidgets('signup and recovery are available when signed out', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backend.authUserProvider.overrideWith((ref) => Stream.value(null)),
        ],
        child: const ClubAccess(child: Text('private')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('private'), findsNothing);
    expect(find.textContaining('Watch race'), findsOneWidget);
    expect(find.text('Past race replays'), findsOneWidget);
    expect(find.text('Learn more'), findsOneWidget);
    expect(find.text('Docs'), findsOneWidget);
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.textContaining('administrator'), findsOneWidget);
    await tester.tap(find.text('Back to sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Forgot password?'), findsOneWidget);
  });
  for (final approved in [false, true]) {
    testWidgets('protected routes require membership, approved=$approved', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backend.authUserProvider.overrideWith((ref) => Stream.value(user)),
            currentUserProvider.overrideWith(
              (ref) => Stream.value(
                approved
                    ? ClubAuthRepository.toMember(user, null, ['web_admin'])
                    : null,
              ),
            ),
          ],
          child: const ClubAccess(child: MaterialApp(home: Text('private'))),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('private'), approved ? findsOneWidget : findsNothing);
      expect(
        find.text('Check access'),
        approved ? findsNothing : findsOneWidget,
      );
    });
  }
}
