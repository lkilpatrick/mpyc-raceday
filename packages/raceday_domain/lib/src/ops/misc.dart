import 'package:meta/meta.dart';

/// Per-user app profile in a club (skipper/crew/spectator mode, boat).
@immutable
class UserProfile {
  const UserProfile({
    required this.clubId,
    required this.userId,
    this.displayName = '',
    this.appRole,
    this.boatId,
    this.boatLabel,
    this.sailNumber,
    this.boatPosition,
    this.updatedAt,
  });

  final String clubId;
  final String userId;
  final String displayName;
  final String? appRole;
  final String? boatId;
  final String? boatLabel;
  final String? sailNumber;
  final String? boatPosition;
  final DateTime? updatedAt;
}

@immutable
class AuditEntry {
  const AuditEntry({
    required this.clubId,
    required this.action,
    this.id,
    this.userId,
    this.userName = '',
    this.category,
    this.entityType,
    this.entityId,
    this.details = const {},
    this.source = 'app',
    this.createdAt,
  });

  final String clubId;
  final String action;
  final int? id;
  final String? userId;
  final String userName;
  final String? category;
  final String? entityType;
  final String? entityId;
  final Map<String, Object?> details;
  final String source;
  final DateTime? createdAt;
}

abstract interface class ProfileRepository {
  Stream<UserProfile?> watchMyProfile(String clubId);
  Stream<List<UserProfile>> watchProfiles(String clubId, {String? boatId});
  Future<void> saveMyProfile(UserProfile profile);
}

abstract interface class AuditRepository {
  /// Appends as the signed-in user.
  Future<void> log(AuditEntry entry);
  Stream<List<AuditEntry>> watchLog(String clubId, {int limit = 200});
}

abstract interface class PushTokenRepository {
  Future<void> registerToken(String token, {String? clubId, String? platform});
  Future<void> removeToken(String token);
}
