import 'package:meta/meta.dart';

/// A club roster entry (synced from Clubspot). [userId] links it to an app
/// login once the member has signed up.
@immutable
class Member {
  const Member({
    required this.id,
    required this.clubId,
    this.userId,
    this.firstName = '',
    this.lastName = '',
    this.email,
    this.mobileNumber,
    this.memberNumber,
    this.membershipStatus,
    this.membershipCategory,
    this.memberTags = const [],
    this.clubspotId,
    this.signalNumber,
    this.boatName,
    this.sailNumber,
    this.boatClass,
    this.phrfRating,
    this.emergencyContactName,
    this.emergencyContactPhone,
    this.profilePhotoUrl,
    this.boatPhotoUrl,
    this.appMode,
    this.notificationsEnabled = true,
    this.isActive = true,
    this.lastSyncedAt,
    this.lastLoginAt,
  });

  final String id;
  final String clubId;
  final String? userId;
  final String firstName;
  final String lastName;
  final String? email;
  final String? mobileNumber;
  final String? memberNumber;
  final String? membershipStatus;
  final String? membershipCategory;
  final List<String> memberTags;
  final String? clubspotId;
  final String? signalNumber;
  final String? boatName;
  final String? sailNumber;
  final String? boatClass;
  final int? phrfRating;
  final String? emergencyContactName;
  final String? emergencyContactPhone;
  final String? profilePhotoUrl;
  final String? boatPhotoUrl;
  final String? appMode;
  final bool notificationsEnabled;
  final bool isActive;
  final DateTime? lastSyncedAt;
  final DateTime? lastLoginAt;

  String get displayName {
    final n = '$firstName $lastName'.trim();
    return n.isEmpty ? (email ?? '') : n;
  }
}

/// The fields a member may change on their own record.
@immutable
class MemberProfileUpdate {
  const MemberProfileUpdate({
    this.emergencyContactName,
    this.emergencyContactPhone,
    this.profilePhotoUrl,
    this.boatPhotoUrl,
    this.appMode,
    this.notificationsEnabled,
    this.boatName,
    this.sailNumber,
    this.boatClass,
    this.phrfRating,
  });

  final String? emergencyContactName;
  final String? emergencyContactPhone;
  final String? profilePhotoUrl;
  final String? boatPhotoUrl;
  final String? appMode;
  final bool? notificationsEnabled;
  final String? boatName;
  final String? sailNumber;
  final String? boatClass;
  final int? phrfRating;
}
