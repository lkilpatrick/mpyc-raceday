import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

/// The signed-in user's id, or '' when signed out. For code without a ref;
/// widgets should prefer `currentUidProvider`.
String currentUserId() => Supabase.instance.client.auth.currentUser?.id ?? '';

/// A display name for the signed-in user (profile name, else email).
String currentUserName({String fallback = ''}) {
  final u = Supabase.instance.client.auth.currentUser;
  if (u == null) return fallback;
  final meta = u.userMetadata ?? const {};
  final name = meta['display_name'] ?? meta['full_name'] ?? meta['name'];
  if (name is String && name.isNotEmpty) return name;
  return u.email ?? fallback;
}
