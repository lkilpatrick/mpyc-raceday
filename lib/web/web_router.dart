import 'package:firebase_auth/firebase_auth.dart';
import 'package:go_router/go_router.dart';
import 'package:mpyc_raceday/core/app_config.dart';
import 'package:mpyc_raceday/features/admin/presentation/web/admin_dashboard_page.dart';
import 'package:mpyc_raceday/features/admin/presentation/web/member_management_page.dart';
import 'package:mpyc_raceday/features/admin/presentation/web/sync_dashboard_panel.dart';
import 'package:mpyc_raceday/features/admin/presentation/web/system_settings_page.dart';
import 'package:mpyc_raceday/features/auth/presentation/web/admin_profile_page.dart';
import 'package:mpyc_raceday/features/auth/presentation/web/no_access_page.dart';
import 'package:mpyc_raceday/features/auth/presentation/web/web_login_page.dart';
import 'package:mpyc_raceday/features/boat_checkin/presentation/web/event_checkin_page.dart';
import 'package:mpyc_raceday/features/boat_checkin/presentation/web/fleet_management_page.dart';
import 'package:mpyc_raceday/features/checklists/presentation/web/checklist_completion_history_page.dart';
import 'package:mpyc_raceday/features/checklists/presentation/web/checklist_compliance_dashboard.dart';
import 'package:mpyc_raceday/features/checklists/presentation/web/checklist_templates_page.dart';
import 'package:mpyc_raceday/features/courses/presentation/web/course_configuration_page.dart';
import 'package:mpyc_raceday/features/courses/presentation/web/course_sheet_page.dart';
import 'package:mpyc_raceday/features/courses/presentation/web/fleet_broadcast_history_page.dart';
import 'package:mpyc_raceday/features/crew_assignment/presentation/web/crew_availability_page.dart';
import 'package:mpyc_raceday/features/crew_assignment/presentation/web/event_management_page.dart';
import 'package:mpyc_raceday/features/crew_assignment/presentation/web/season_calendar_page.dart';
import 'package:mpyc_raceday/features/incidents/presentation/web/incident_management_page.dart';
import 'package:mpyc_raceday/features/maintenance/presentation/web/maintenance_dashboard_page.dart';
import 'package:mpyc_raceday/features/maintenance/presentation/web/maintenance_management_page.dart';
import 'package:mpyc_raceday/features/maintenance/presentation/web/maintenance_reports_panel.dart';
import 'package:mpyc_raceday/features/maintenance/presentation/web/maintenance_schedule_page.dart';
import 'package:mpyc_raceday/features/race_mode/presentation/race_replay_viewer.dart';
import 'package:mpyc_raceday/features/racing_rules/presentation/web/rules_reference_page.dart';
import 'package:mpyc_raceday/features/racing_rules/presentation/web/situation_advisor_page.dart';
import 'package:mpyc_raceday/features/reports/presentation/web/reports_page.dart';
import 'package:mpyc_raceday/features/weather/presentation/web/weather_analytics_panel.dart';
import 'package:mpyc_raceday/features/weather/presentation/web/weather_log_page.dart';
import 'package:mpyc_raceday/routing/refresh_listenable.dart';
import 'package:mpyc_raceday/web/web_shell.dart';

import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

final GoRouter webRouter = GoRouter(
  initialLocation: '/dashboard',
  refreshListenable: AppConfig.useSupabase ? null : StreamRefreshListenable(
    FirebaseAuth.instance.authStateChanges(),
  ),
  redirect: (context, state) {
    final isLoggedIn = AppConfig.useSupabase ? Supabase.instance.client.auth.currentSession != null : FirebaseAuth.instance.currentUser != null;
    final isAuthRoute = state.matchedLocation == '/web-login' ||
        state.matchedLocation == '/no-access';

    if (!isLoggedIn && !isAuthRoute) return '/web-login';
    if (isLoggedIn && state.matchedLocation == '/web-login') return '/dashboard';
    return null;
  },
  routes: [
    GoRoute(
      path: '/web-login',
      builder: (context, state) => const WebLoginPage(),
    ),
    GoRoute(
      path: '/no-access',
      builder: (context, state) => const NoAccessPage(),
    ),
    ShellRoute(
      builder: (context, state, child) {
        return WebShell(
          activeRoute: state.matchedLocation,
          child: child,
        );
      },
      routes: [
        GoRoute(path: '/dashboard', builder: (context, state) => const AdminDashboardPage()),
        GoRoute(path: '/season-calendar', builder: (context, state) => const SeasonCalendarPage()),
        GoRoute(path: '/crew-management', builder: (context, state) => const CrewAvailabilityPage()),
        GoRoute(path: '/members', builder: (context, state) => const MemberManagementPage()),
        GoRoute(path: '/sync-dashboard', builder: (context, state) => const SyncDashboardPanel()),
        GoRoute(path: '/race-events', builder: (context, state) => const EventManagementPage()),
        GoRoute(path: '/courses', builder: (context, state) => const CourseSheetPage()),
        GoRoute(path: '/checklists-admin', builder: (context, state) => const ChecklistTemplatesPage()),
        GoRoute(path: '/checklists-history', builder: (context, state) => const ChecklistCompletionHistoryPage()),
        GoRoute(path: '/checklists-compliance', builder: (context, state) => const ChecklistComplianceDashboard()),
        GoRoute(path: '/maintenance', builder: (context, state) => const MaintenanceDashboardPage()),
        GoRoute(path: '/maintenance-manage', builder: (context, state) => const MaintenanceManagementPage()),
        GoRoute(path: '/maintenance-schedule', builder: (context, state) => const MaintenanceSchedulePage()),
        GoRoute(path: '/maintenance-reports', builder: (context, state) => const MaintenanceReportsPanel()),
        GoRoute(path: '/rules-reference', builder: (context, state) => const RulesReferencePage()),
        GoRoute(path: '/course-config', builder: (context, state) => const CourseConfigurationPage()),
        GoRoute(path: '/fleet-broadcasts', builder: (context, state) => const FleetBroadcastHistoryPage()),
        GoRoute(path: '/incidents', builder: (context, state) => const IncidentManagementPage()),
        GoRoute(path: '/fleet-management', builder: (context, state) => const FleetManagementPage()),
        GoRoute(path: '/event-checkins', builder: (context, state) => const EventCheckinPage()),
        GoRoute(path: '/weather-logs', builder: (context, state) => const WeatherLogPage()),
        GoRoute(path: '/weather-analytics', builder: (context, state) => const WeatherAnalyticsPanel()),
        GoRoute(path: '/reports', builder: (context, state) => const ReportsPage()),
        GoRoute(path: '/system-settings', builder: (context, state) => const SystemSettingsPage()),
        GoRoute(path: '/situation-advisor', builder: (context, state) => const SituationAdvisorPage()),
        GoRoute(path: '/settings', builder: (context, state) => const AdminProfilePage()),
        GoRoute(
          path: '/race-replay/:eventId',
          builder: (context, state) {
            final eventId = state.pathParameters['eventId']!;
            final name = state.uri.queryParameters['name'] ?? 'Race Replay';
            return RaceReplayViewer(
              eventId: eventId,
              eventName: name,
              embedded: true,
            );
          },
        ),
        GoRoute(
          path: '/race-live-delayed/:eventId',
          builder: (context, state) {
            final eventId = state.pathParameters['eventId']!;
            final name = state.uri.queryParameters['name'] ?? 'Delayed Live';
            return RaceReplayViewer(
              eventId: eventId,
              eventName: name,
              embedded: true,
              delayDuration: const Duration(minutes: 5),
            );
          },
        ),
      ],
    ),
  ],
);
