import 'package:meta/meta.dart';

/// Per-club roles. A user's roles are per club and come only from the
/// club's membership record (never from a row the user can edit).
enum AppRole {
  webAdmin('web_admin'),
  clubBoard('club_board'),
  rcChair('rc_chair'),
  skipper('skipper'),
  crew('crew'),
  member('member');

  const AppRole(this.wire);

  /// Value used by the backend (`app_role` enum in Postgres).
  final String wire;

  static AppRole? fromWire(String? s) {
    for (final r in values) {
      if (r.wire == s) return r;
    }
    return null;
  }
}

/// Role checks that mirror the database's RLS helpers.
extension RoleSet on Set<AppRole> {
  bool get isWebAdmin => contains(AppRole.webAdmin);
  bool get isBoard => contains(AppRole.webAdmin) || contains(AppRole.clubBoard);
  bool get isRc => contains(AppRole.webAdmin) || contains(AppRole.rcChair);
  bool get isRcOrSkipper => isRc || contains(AppRole.skipper);

  /// Has a racing or RC role. RC duty on today's event also counts on the
  /// server (see private.is_participant) even with no role.
  bool get isParticipant =>
      isRc || contains(AppRole.skipper) || contains(AppRole.crew);

  /// Read-only race viewer (no racing or RC role).
  bool get isViewer => !isParticipant;
}

@immutable
class Club {
  const Club({
    required this.id,
    required this.slug,
    required this.name,
    required this.shortName,
    this.timezone = 'America/Los_Angeles',
    this.homeLat,
    this.homeLon,
    this.branding = const {},
  });

  final String id;
  final String slug;
  final String name;
  final String shortName;
  final String timezone;
  final double? homeLat;
  final double? homeLon;

  /// Colours, logo paths and other non-secret branding.
  final Map<String, Object?> branding;
}

/// The signed-in user's membership of one club.
@immutable
class ClubMembership {
  const ClubMembership({
    required this.clubId,
    required this.userId,
    required this.roles,
    this.clubSlug,
    this.clubName,
  });

  final String clubId;
  final String userId;
  final Set<AppRole> roles;
  final String? clubSlug;
  final String? clubName;
}
