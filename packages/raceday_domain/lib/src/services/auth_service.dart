import 'package:meta/meta.dart';

@immutable
class AuthUser {
  const AuthUser({
    required this.id,
    this.email,
    this.displayName,
    this.testDevice,
  });
  final int? testDevice;

  final String id;
  final String? email;
  final String? displayName;
}

/// Sign-in and session. Replaces direct FirebaseAuth use.
abstract interface class AuthService {
  AuthUser? get currentUser;
  Stream<AuthUser?> authStateChanges();

  Future<AuthUser> signInWithPassword(String email, String password);
  Future<AuthUser> signUpWithPassword(String email, String password);

  /// Sends a one-time sign-in code by email (replaces the custom
  /// verification-code flow).
  Future<void> sendEmailCode(String email);
  Future<AuthUser> verifyEmailCode(String email, String code);

  Future<void> sendPasswordReset(String email);
  Future<void> updatePassword(String newPassword);
  Future<void> signOut();
}
