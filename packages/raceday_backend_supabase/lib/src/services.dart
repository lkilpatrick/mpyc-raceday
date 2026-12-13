import 'dart:typed_data';

import 'package:raceday_domain/data.dart';
import 'package:supabase/supabase.dart' hide AuthUser, FunctionsClient;

AuthUser _user(User u) => AuthUser(
  id: u.id,
  email: u.email,
  testDevice: u.appMetadata['raceday_test_device'] as int?,
  displayName:
      (u.userMetadata?['display_name'] ?? u.userMetadata?['full_name'])
          as String?,
);

class SupabaseAuthService implements AuthService {
  SupabaseAuthService(this.db, {this.emailRedirectTo});
  final SupabaseClient db;

  /// Where password-reset and sign-up links land (deep link or web URL).
  final String? emailRedirectTo;

  GoTrueClient get _auth => db.auth;

  AuthUser _require(User? u) {
    if (u == null) throw StateError('Sign-in did not return a user');
    return _user(u);
  }

  @override
  AuthUser? get currentUser {
    final u = _auth.currentUser;
    return u == null ? null : _user(u);
  }

  @override
  Stream<AuthUser?> authStateChanges() => _auth.onAuthStateChange.map((s) {
    final u = s.session?.user;
    return u == null ? null : _user(u);
  });

  @override
  Future<AuthUser> signInWithPassword(String email, String password) async =>
      _require(
        (await _auth.signInWithPassword(email: email, password: password)).user,
      );

  @override
  Future<AuthUser> signUpWithPassword(String email, String password) async =>
      _require(
        (await _auth.signUp(
          email: email,
          password: password,
          emailRedirectTo: emailRedirectTo,
        )).user,
      );

  @override
  Future<void> sendEmailCode(String email) =>
      _auth.signInWithOtp(email: email, shouldCreateUser: true);

  @override
  Future<AuthUser> verifyEmailCode(String email, String code) async => _require(
    (await _auth.verifyOTP(
      email: email,
      token: code,
      type: OtpType.email,
    )).user,
  );

  @override
  Future<void> sendPasswordReset(String email) =>
      _auth.resetPasswordForEmail(email, redirectTo: emailRedirectTo);

  @override
  Future<void> updatePassword(String newPassword) =>
      _auth.updateUser(UserAttributes(password: newPassword));

  @override
  Future<void> signOut() => _auth.signOut();
}

class SupabaseFileStorage implements FileStorage {
  SupabaseFileStorage(this.db);
  final SupabaseClient db;

  @override
  Future<String> upload(
    String bucket,
    String path,
    Uint8List bytes, {
    String? contentType,
  }) async {
    await db.storage
        .from(bucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(contentType: contentType, upsert: true),
        );
    return path;
  }

  @override
  Future<Uri> signedUrl(
    String bucket,
    String path, {
    Duration expiresIn = const Duration(hours: 1),
  }) async => Uri.parse(
    await db.storage.from(bucket).createSignedUrl(path, expiresIn.inSeconds),
  );

  @override
  Future<void> delete(String bucket, String path) =>
      db.storage.from(bucket).remove([path]);
}

class SupabaseFunctionsClient implements FunctionsClient {
  SupabaseFunctionsClient(this.db);
  final SupabaseClient db;

  @override
  Future<Map<String, Object?>> call(
    String name, [
    Map<String, Object?> body = const {},
  ]) async {
    final res = await db.functions.invoke(name, body: body);
    final data = res.data;
    if (data is Map) return Map<String, Object?>.from(data);
    return {'data': data};
  }
}
