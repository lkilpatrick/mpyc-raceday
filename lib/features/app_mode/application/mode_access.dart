import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpyc_raceday/core/app_config.dart';
import 'package:mpyc_raceday/core/backend_providers.dart' as backend;
import 'package:mpyc_raceday/core/clock.dart';
import 'package:mpyc_raceday/features/app_mode/data/app_mode.dart';
import 'package:mpyc_raceday/features/auth/data/auth_providers.dart';
import 'package:mpyc_raceday/features/auth/data/models/member.dart';
import 'package:mpyc_raceday/features/crew_assignment/domain/crew_assignment_repository.dart';
import 'package:mpyc_raceday/features/crew_assignment/presentation/crew_assignment_providers.dart';

/// The mode everyone gets: the race viewer (onshore), which shows races
/// with a delay.
const AppMode viewerMode = AppMode.onshore;

/// How far behind real time the race viewer shows boat positions.
const Duration viewerDelay = Duration(minutes: 5);

/// Whether [assignments] hold a race committee duty on the same calendar
/// day as [now] that the member hasn't declined.
bool hasRcDutyOn(Iterable<MyAssignment> assignments, DateTime now) {
  return assignments.any((a) {
    if (a.status == ConfirmationStatus.declined) return false;
    final d = a.event.date.toLocal();
    final n = now.toLocal();
    return d.year == n.year && d.month == n.month && d.day == n.day;
  });
}

/// Race statuses during which boats are racing (RRS definition "Racing":
/// from the preparatory signal until they finish). `start_pending` covers
/// the start sequence, `running` the race itself.
const racingStatuses = {'start_pending', 'running'};

/// Which phone modes a member may use.
///
/// * Race Committee: on RC duty today, or an RC chair / web admin.
/// * Skipper / Crew: members with that role (admins get every mode).
/// * Race viewer (onshore): everyone, except skippers and crew while a
///   race is in progress (RRS 41, outside help). RC on duty and admins
///   keep it.
Set<AppMode> allowedAppModes({
  required List<MemberRole> roles,
  required bool onRcDutyToday,
  bool raceInProgress = false,
}) {
  final isAdmin = roles.contains(MemberRole.webAdmin);
  final isRc = isAdmin || roles.contains(MemberRole.rcChair) || onRcDutyToday;
  final isCompetitor =
      roles.contains(MemberRole.skipper) || roles.contains(MemberRole.crew);
  return {
    if (isRc) AppMode.raceCommittee,
    if (isAdmin || roles.contains(MemberRole.skipper)) AppMode.skipper,
    if (isAdmin || roles.contains(MemberRole.crew)) AppMode.crew,
    if (!(raceInProgress && isCompetitor && !isRc)) viewerMode,
  };
}

/// Fallback order when the saved mode isn't allowed.
const _fallbackOrder = [
  viewerMode,
  AppMode.skipper,
  AppMode.crew,
  AppMode.raceCommittee,
];

/// The mode to use when [saved] isn't allowed: the race viewer if
/// possible, otherwise the member's racing mode.
AppMode fallbackAppMode(Set<AppMode> allowed) =>
    _fallbackOrder.firstWhere(allowed.contains, orElse: () => viewerMode);

/// The saved mode if it's allowed, otherwise [fallbackAppMode]. While
/// access is still loading ([allowed] is null) the saved mode stands, so
/// the shell doesn't flash to another mode on startup.
AppMode resolveAppMode(AppMode saved, Set<AppMode>? allowed) {
  if (allowed == null || allowed.contains(saved)) return saved;
  return fallbackAppMode(allowed);
}

/// Today's race event and its RC status.
class RaceDayStatus {
  const RaceDayStatus({required this.eventId, required this.status});
  final String eventId;
  final String status;

  bool get isRacing => racingStatuses.contains(status);
}

/// Today's race events, with the one racing first. Empty when there's no
/// race today.

final todaysRacesProvider = StreamProvider<List<RaceDayStatus>>((ref) {
  if (AppConfig.useSupabase) {
    final club = ref.watch(backend.currentClubProvider).value;
    if (club == null) return Stream.value(const []);
    return ref
        .watch(backend.raceEventRepositoryProvider)
        .watchTodaysEvents(club.id)
        .map(
          (events) => [
            for (final e in events)
              RaceDayStatus(eventId: e.id, status: e.sessionStatus.wire),
          ]..sort((a, b) => (b.isRacing ? 1 : 0) - (a.isRacing ? 1 : 0)),
        );
  }
  final now = ref.watch(clockProvider)();
  final start = DateTime(now.year, now.month, now.day);
  final end = start.add(const Duration(days: 1));
  return FirebaseFirestore.instance
      .collection('race_events')
      .where('date', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
      .where('date', isLessThan: Timestamp.fromDate(end))
      .snapshots()
      .map((snap) {
        final races = [
          for (final d in snap.docs)
            RaceDayStatus(
              eventId: d.id,
              status: d.data()['status'] as String? ?? '',
            ),
        ];
        races.sort((a, b) => (b.isRacing ? 1 : 0) - (a.isRacing ? 1 : 0));
        return races;
      });
});

/// Whether any race today is between its preparatory signal and finish.
final raceInProgressProvider = Provider<bool>((ref) {
  final races = ref.watch(todaysRacesProvider).value ?? const [];
  return races.any((r) => r.isRacing);
});

final dutyEventIdsProvider = StreamProvider.autoDispose<Set<String>>((ref) {
  final club = ref.watch(backend.currentClubProvider).value;
  if (club == null) return Stream.value(const {});
  return ref
      .watch(backend.raceEventRepositoryProvider)
      .watchMySlots(club.id)
      .map(
        (slots) => {
          for (final slot in slots)
            if (slot.status.name != 'declined') slot.eventId,
        },
      );
});

/// Modes the signed-in member may use, or null while roles or duty
/// assignments are still loading.
final allowedAppModesProvider = Provider<Set<AppMode>?>((ref) {
  final member = ref.watch(currentUserProvider);
  if (AppConfig.useSupabase) {
    final ids = ref.watch(dutyEventIdsProvider).value ?? const <String>{};
    final races =
        ref.watch(todaysRacesProvider).value ?? const <RaceDayStatus>[];
    return allowedAppModes(
      roles: member.value?.roles ?? const [],
      onRcDutyToday: races.any((r) => ids.contains(r.eventId)),
      raceInProgress: races.any((r) => r.isRacing),
    );
  }
  final assignments = ref.watch(myAssignmentsProvider);
  if (!member.hasValue && !member.hasError) return null;
  if (!assignments.hasValue && !assignments.hasError) return null;
  final now = ref.watch(clockProvider)();
  return allowedAppModes(
    roles: member.value?.roles ?? const [],
    onRcDutyToday: hasRcDutyOn(assignments.value ?? const [], now),
    raceInProgress: ref.watch(raceInProgressProvider),
  );
});

/// Whether the member sees boat positions in real time. Race committee on
/// duty, RC chairs and admins do; everyone else gets the race viewer's
/// [viewerDelay].
final seesRealTimePositionsProvider = Provider<bool>((ref) {
  return ref.watch(allowedAppModesProvider)?.contains(AppMode.raceCommittee) ??
      false;
});

/// The mode the app should show right now.
final effectiveAppModeProvider = Provider<AppMode>((ref) {
  final saved = ref.watch(appModeProvider).value ?? currentAppMode();
  return resolveAppMode(saved, ref.watch(allowedAppModesProvider));
});

/// First route of each mode's bottom navigation.
String homeRouteFor(AppMode mode) => switch (mode) {
  AppMode.raceCommittee => '/rc-home',
  AppMode.skipper => '/skipper-home',
  AppMode.crew => '/crew-home',
  AppMode.onshore => '/onshore-home',
};

/// The mode a route belongs to, or null for routes any member may open.
AppMode? modeForRoute(String location) {
  bool under(String p) => location == p || location.startsWith('$p/');
  const rc = [
    '/rc-home',
    '/rc-timing',
    '/rc-scoring',
    '/rc-weather',
    '/rc-more',
    '/rc-race',
    '/rc-race-history',
    '/timing',
    '/courses/select',
    '/courses/broadcast',
    '/checkin',
  ];
  const skipper = [
    '/skipper-home',
    '/skipper-race-tab',
    '/skipper-results-tab',
    '/skipper-rules-tab',
    '/skipper-more',
    '/skipper-checkin',
    '/skipper-race',
    '/skipper-profile',
  ];
  const crew = [
    '/crew-home',
    '/crew-rules-tab',
    '/crew-more',
    '/crew-dashboard',
    '/crew-chat',
    '/crew-profile',
  ];
  const viewer = [
    '/onshore-home',
    '/onshore-live',
    '/onshore-results',
    '/onshore-weather',
    '/onshore-more',
    '/spectator',
    '/race-live-delayed',
    '/race-replay',
  ];
  if (rc.any(under)) return AppMode.raceCommittee;
  if (viewer.any(under)) return viewerMode;
  if (skipper.any(under)) return AppMode.skipper;
  if (crew.any(under)) return AppMode.crew;
  return null;
}
