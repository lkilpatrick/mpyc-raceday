import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend_providers.dart';
import '../../auth/data/auth_providers.dart';
import '../data/incidents_repository_domain.dart';
import '../data/models/race_incident.dart';
import '../domain/incidents_repository.dart';

final incidentsRepositoryProvider = Provider<IncidentsRepository>((ref) {
  final club = ref.watch(currentClubProvider).value;
  if (club == null) throw StateError('Sign in to a club to see incidents');
  return DomainIncidentsRepository(
    clubId: club.id,
    incidents: ref.watch(incidentRepositoryProvider),
    authorName: ref.watch(currentUserProvider).value?.displayName ?? '',
  );
});

final allIncidentsProvider = StreamProvider<List<RaceIncident>>((ref) {
  return ref.watch(incidentsRepositoryProvider).watchIncidents();
});

final eventIncidentsProvider =
    StreamProvider.family<List<RaceIncident>, String>((ref, eventId) {
  return ref.watch(incidentsRepositoryProvider).watchIncidents(
    eventId: eventId.isEmpty ? null : eventId,
  );
});

final incidentDetailProvider =
    FutureProvider.family<RaceIncident?, String>((ref, id) {
  return ref.watch(incidentsRepositoryProvider).getIncident(id);
});
