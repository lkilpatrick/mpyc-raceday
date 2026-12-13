import 'package:mpyc_raceday/features/auth/data/models/member.dart';

/// Route-level access for the web admin: the single source of truth.
///
/// `null` means any signed-in user who can open the web dashboard. A list
/// means one of those roles is required; `webAdmin` can open everything.
/// Unknown routes are denied. Event detail routes are matched below.
const Map<String, List<MemberRole>?> webRouteRoles = {
  '/dashboard': null,
  '/season-calendar': null,
  '/settings': null,
  // Race operations — web_admin + rc_chair
  '/race-events': [MemberRole.webAdmin, MemberRole.rcChair],
  '/crew-management': [MemberRole.webAdmin, MemberRole.rcChair],
  '/courses': [MemberRole.webAdmin, MemberRole.rcChair],
  '/course-config': [MemberRole.webAdmin, MemberRole.rcChair],
  '/checklists-admin': [MemberRole.webAdmin, MemberRole.rcChair],
  '/checklists-history': [MemberRole.webAdmin, MemberRole.rcChair],
  '/checklists-compliance': [MemberRole.webAdmin, MemberRole.rcChair],
  '/incidents': [MemberRole.webAdmin, MemberRole.rcChair],
  '/rules-reference': [MemberRole.webAdmin, MemberRole.rcChair],
  '/situation-advisor': [MemberRole.webAdmin, MemberRole.rcChair],
  '/weather-logs': [MemberRole.webAdmin, MemberRole.rcChair],
  '/weather-analytics': [MemberRole.webAdmin, MemberRole.rcChair],
  '/fleet-broadcasts': [MemberRole.webAdmin, MemberRole.rcChair],
  '/fleet-management': [MemberRole.webAdmin, MemberRole.rcChair],
  '/event-checkins': [MemberRole.webAdmin, MemberRole.rcChair],
  // Maintenance — web_admin + rc_chair
  '/maintenance': [MemberRole.webAdmin, MemberRole.rcChair],
  '/maintenance-manage': [MemberRole.webAdmin, MemberRole.rcChair],
  '/maintenance-schedule': [MemberRole.webAdmin, MemberRole.rcChair],
  '/maintenance-reports': [MemberRole.webAdmin, MemberRole.rcChair],
  // Reports — web_admin + club_board
  '/reports': [MemberRole.webAdmin, MemberRole.clubBoard],
  // Admin only
  '/members': [MemberRole.webAdmin],
  '/sync-dashboard': [MemberRole.webAdmin],
  '/system-settings': [MemberRole.webAdmin],
};

final _eventRoute = RegExp(r'^/(race-replay|race-live-delayed)/[^/]+$');

bool hasWebRouteAccess(String route, List<MemberRole> userRoles) {
  if (!userRoles.any(webDashboardRoles.contains)) return false;
  final uri = Uri.tryParse(route);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return false;
  final path = uri.path.replaceFirst(RegExp(r'/+$'), '');
  if (_eventRoute.hasMatch(path)) return true;
  if (!webRouteRoles.containsKey(path)) return false;
  final allowed = webRouteRoles[path];
  return allowed == null || userRoles.any(allowed.contains);
}
