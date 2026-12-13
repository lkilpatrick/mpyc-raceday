import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/auth/data/models/member.dart';
import 'package:mpyc_raceday/routing/route_access.dart';
import 'package:mpyc_raceday/web/navigation/web_sidebar.dart';

bool hasRouteAccess(String route, List<MemberRole> roles) =>
    hasWebRouteAccess(route, roles);

const _routeRoles = webRouteRoles;

void main() {
  group('Route access — web_admin', () {
    const roles = [MemberRole.webAdmin];

    test('can access all routes', () {
      for (final route in _routeRoles.keys) {
        expect(
          hasRouteAccess(route, roles),
          true,
          reason: 'web_admin should access $route',
        );
      }
    });
  });

  group('Route access — rc_chair', () {
    const roles = [MemberRole.rcChair];

    test('can access public routes', () {
      expect(hasRouteAccess('/dashboard', roles), true);
      expect(hasRouteAccess('/season-calendar', roles), true);
      expect(hasRouteAccess('/settings', roles), true);
    });

    test('can access race operations', () {
      expect(hasRouteAccess('/race-events', roles), true);
      expect(hasRouteAccess('/crew-management', roles), true);
      expect(hasRouteAccess('/courses', roles), true);
      expect(hasRouteAccess('/incidents', roles), true);
      expect(hasRouteAccess('/fleet-management', roles), true);
      expect(hasRouteAccess('/event-checkins', roles), true);
    });

    test('can access maintenance', () {
      expect(hasRouteAccess('/maintenance', roles), true);
      expect(hasRouteAccess('/maintenance-manage', roles), true);
      expect(hasRouteAccess('/maintenance-schedule', roles), true);
    });

    test('cannot access admin-only routes', () {
      expect(hasRouteAccess('/members', roles), false);
      expect(hasRouteAccess('/sync-dashboard', roles), false);
      expect(hasRouteAccess('/system-settings', roles), false);
    });

    test('cannot access reports (club_board only)', () {
      expect(hasRouteAccess('/reports', roles), false);
    });
  });

  group('Route access — club_board', () {
    const roles = [MemberRole.clubBoard];

    test('can access public routes', () {
      expect(hasRouteAccess('/dashboard', roles), true);
      expect(hasRouteAccess('/season-calendar', roles), true);
      expect(hasRouteAccess('/settings', roles), true);
    });

    test('can access reports', () {
      expect(hasRouteAccess('/reports', roles), true);
    });

    test('cannot access race operations', () {
      expect(hasRouteAccess('/race-events', roles), false);
      expect(hasRouteAccess('/incidents', roles), false);
      expect(hasRouteAccess('/fleet-management', roles), false);
    });

    test('cannot access admin-only routes', () {
      expect(hasRouteAccess('/members', roles), false);
      expect(hasRouteAccess('/sync-dashboard', roles), false);
      expect(hasRouteAccess('/system-settings', roles), false);
    });

    test('cannot access maintenance', () {
      expect(hasRouteAccess('/maintenance', roles), false);
      expect(hasRouteAccess('/maintenance-manage', roles), false);
    });
  });

  group('Route access — multi-role', () {
    test('rc_chair + club_board can access both race ops and reports', () {
      const roles = [MemberRole.rcChair, MemberRole.clubBoard];
      expect(hasRouteAccess('/race-events', roles), true);
      expect(hasRouteAccess('/reports', roles), true);
      expect(hasRouteAccess('/incidents', roles), true);
    });

    test('rc_chair + club_board still cannot access admin-only', () {
      const roles = [MemberRole.rcChair, MemberRole.clubBoard];
      expect(hasRouteAccess('/members', roles), false);
      expect(hasRouteAccess('/system-settings', roles), false);
    });
  });

  test('mobile-only and unapproved users cannot open web routes', () {
    for (final roles in [
      <MemberRole>[],
      [MemberRole.member],
      [MemberRole.skipper],
      [MemberRole.crew],
    ]) {
      for (final route in [
        ..._routeRoles.keys,
        '/race-replay/abc',
        '/race-live-delayed/abc',
      ]) {
        expect(hasRouteAccess(route, roles), isFalse, reason: '$route $roles');
      }
    }
  });

  test('only known routes are allowed, including both event pages', () {
    for (final role in MemberRole.values) {
      expect(hasRouteAccess('/unknown', [role]), isFalse);
      expect(hasRouteAccess('/race-replay/', [role]), isFalse);
      expect(hasRouteAccess('/race-replay/a/b', [role]), isFalse);
      expect(
        hasRouteAccess('/members/?tab=1', [role]),
        role == MemberRole.webAdmin,
      );
      for (final route in ['/race-replay/id', '/race-live-delayed/id']) {
        expect(hasRouteAccess(route, [role]), webDashboardRoles.contains(role));
      }
    }
  });

  group('Route map completeness', () {
    test('all expected routes are in the map', () {
      final expectedRoutes = [
        '/dashboard',
        '/season-calendar',
        '/settings',
        '/race-events',
        '/crew-management',
        '/courses',
        '/course-config',
        '/checklists-admin',
        '/checklists-history',
        '/checklists-compliance',
        '/incidents',
        '/rules-reference',
        '/situation-advisor',
        '/weather-logs',
        '/weather-analytics',
        '/fleet-broadcasts',
        '/fleet-management',
        '/event-checkins',
        '/maintenance',
        '/maintenance-manage',
        '/maintenance-schedule',
        '/maintenance-reports',
        '/reports',
        '/members',
        '/sync-dashboard',
        '/system-settings',
      ];

      for (final route in expectedRoutes) {
        expect(
          _routeRoles.containsKey(route),
          true,
          reason: 'Missing route: $route',
        );
      }
    });

    test('admin-only routes require exactly webAdmin', () {
      final adminOnlyRoutes = [
        '/members',
        '/sync-dashboard',
        '/system-settings',
      ];
      for (final route in adminOnlyRoutes) {
        final allowed = _routeRoles[route]!;
        expect(allowed, [
          MemberRole.webAdmin,
        ], reason: '$route should be admin-only');
      }
    });
  });

  test('sidebar entries match the permissions of each role', () {
    Set<String> visible(MemberRole role) => {
      for (final item in webNavItems)
        if (item.isVisibleTo([role])) item.route,
    };
    final all = webNavItems.map((item) => item.route).toSet();
    expect(visible(MemberRole.webAdmin), all);
    expect(visible(MemberRole.clubBoard), {
      '/dashboard',
      '/season-calendar',
      '/settings',
      '/reports',
    });
    expect(
      visible(MemberRole.rcChair),
      all.difference({
        '/members',
        '/sync-dashboard',
        '/system-settings',
        '/reports',
      }),
    );
    for (final role in [
      MemberRole.member,
      MemberRole.skipper,
      MemberRole.crew,
    ]) {
      expect(visible(role), isEmpty);
    }
  });
}
