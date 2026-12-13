import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend_providers.dart';
import '../../../core/race_day_providers.dart';
import '../../courses/data/models/fleet.dart';
import '../data/boat_checkin_repository_domain.dart';
import '../data/models/boat.dart';
import '../data/models/boat_checkin.dart';
import '../domain/boat_checkin_repository.dart';

final boatCheckinRepositoryProvider = Provider<BoatCheckinRepository>((ref) {
  final club = ref.watch(currentClubProvider).value;
  if (club == null) throw StateError('Sign in to a club to check in boats');
  return DomainBoatCheckinRepository(
    clubId: club.id,
    checkins: ref.watch(checkinRepositoryProvider),
    boats: ref.watch(boatRepositoryProvider),
    events: ref.watch(raceEventRepositoryProvider),
  );
});

final eventCheckinsProvider =
    StreamProvider.family<List<BoatCheckin>, String>((ref, eventId) {
  refreshOnRaceStatus(ref, eventId);
  return ref.watch(boatCheckinRepositoryProvider).watchCheckins(eventId);
});

final checkinCountProvider =
    Provider.family<int, String>((ref, eventId) {
  return ref.watch(eventCheckinsProvider(eventId)).value?.length ?? 0;
});

final checkinsClosedProvider =
    StreamProvider.family<bool, String>((ref, eventId) {
  return ref.watch(boatCheckinRepositoryProvider).watchCheckinsClosed(eventId);
});

final fleetProvider = StreamProvider<List<Boat>>((ref) {
  return ref.watch(boatCheckinRepositoryProvider).watchFleet();
});

final fleetDefinitionsProvider = StreamProvider<List<Fleet>>((ref) {
  return ref.watch(boatCheckinRepositoryProvider).watchFleetDefinitions();
});

final boatsNotCheckedInProvider =
    FutureProvider.family<List<Boat>, String>((ref, eventId) {
  return ref.watch(boatCheckinRepositoryProvider).getBoatsNotCheckedIn(eventId);
});
