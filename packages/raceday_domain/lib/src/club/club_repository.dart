import 'club.dart';

/// Club record, memberships/roles and non-secret club settings.
abstract interface class ClubRepository {
  Future<Club?> getClub(String clubId);
  Future<Club?> getClubBySlug(String slug);

  /// Clubs the signed-in user belongs to, with their roles.
  Future<List<ClubMembership>> myMemberships();

  /// Joins the club with no roles, as a race viewer. No-op if already a
  /// member. Returns the club id.
  Future<String> joinAsViewer(String clubSlug);

  /// All memberships in a club (web admins only).
  Stream<List<ClubMembership>> watchMemberships(String clubId);
  Future<void> setRoles(String clubId, String userId, Set<AppRole> roles);

  /// Key/value settings (e.g. 'courses', 'weather_alerts', 'timing').
  Future<Map<String, Object?>?> getSetting(String clubId, String key);
  Stream<Map<String, Object?>?> watchSetting(String clubId, String key);
  Future<void> setSetting(
    String clubId,
    String key,
    Map<String, Object?> value,
  );

  /// Integration config (non-secret) and secret (write-only from the app).
  Future<Map<String, Object?>?> getIntegrationConfig(
    String clubId,
    String provider,
  );
  Future<void> setIntegrationConfig(
    String clubId,
    String provider,
    Map<String, Object?> config,
  );
  Future<void> setIntegrationSecret(
    String clubId,
    String provider,
    String secret,
  );
}
