import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend_providers.dart';
import '../../../core/current_user.dart';
import '../data/crew_assignment_repository_domain.dart';
import '../domain/crew_assignment_repository.dart';

final crewAssignmentRepositoryProvider = Provider<CrewAssignmentRepository>((
  ref,
) {
  final club = ref.watch(currentClubProvider).value;
  if (club == null) throw StateError('Sign in to a club to see the calendar');
  return DomainCrewAssignmentRepository(
    clubId: club.id,
    events: ref.watch(raceEventRepositoryProvider),
    members: ref.watch(memberRepositoryProvider),
    incidents: ref.watch(incidentRepositoryProvider),
    checklists: ref.watch(checklistRepositoryProvider),
    weather: ref.watch(weatherRepositoryProvider),
    functions: ref.watch(functionsClientProvider),
  );
});

final currentUserIdProvider = Provider<String>((ref) {
  return currentUserId();
});

/// The signed-in user's roster (members) id; RC duty slots point at it.
final myMemberIdProvider = StreamProvider<String?>((ref) async* {
  final club = await ref.watch(currentClubProvider.future);
  if (club == null) {
    yield null;
    return;
  }
  yield* ref
      .watch(memberRepositoryProvider)
      .watchMyMember(club.id)
      .map((m) => m?.id);
});

final upcomingEventsProvider = StreamProvider<List<RaceEvent>>((ref) {
  return ref.watch(crewAssignmentRepositoryProvider).watchUpcomingEvents();
});

final myAssignmentsProvider = StreamProvider<List<MyAssignment>>((ref) {
  final userId = ref.watch(currentUserIdProvider);
  return ref.watch(crewAssignmentRepositoryProvider).watchMyAssignments(userId);
});

final eventDetailProvider = StreamProvider.family<EventDetailData, String>((
  ref,
  eventId,
) {
  return ref.watch(crewAssignmentRepositoryProvider).watchEventDetail(eventId);
});

final seriesProvider = StreamProvider<List<SeriesDefinition>>((ref) {
  return ref.watch(crewAssignmentRepositoryProvider).watchSeries();
});

final nextDutyProvider = Provider<AsyncValue<MyAssignment?>>((ref) {
  final assignments = ref.watch(myAssignmentsProvider);
  return assignments.whenData((items) {
    if (items.isEmpty) return null;
    final sorted = [...items]
      ..sort((a, b) => a.event.date.compareTo(b.event.date));
    return sorted.first;
  });
});

/// Active members who can take an RC duty slot, fairest first.
final crewCandidatesProvider = FutureProvider.autoDispose
    .family<List<CrewCandidate>, String>(
      (ref, eventId) =>
          ref.watch(crewAssignmentRepositoryProvider).crewCandidates(eventId),
    );
