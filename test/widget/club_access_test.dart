import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/backend_providers.dart' as backend;
import 'package:mpyc_raceday/features/auth/data/auth_providers.dart';
import 'package:mpyc_raceday/features/auth/data/supabase_auth_repository.dart';
import 'package:mpyc_raceday/features/auth/presentation/club_access.dart';
import 'package:raceday_domain/data.dart' as d;

const user = d.AuthUser(id: 'test', email: 'test@example.invalid');

void main() {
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
