import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_config.dart';
import '../../../core/backend_providers.dart';
import '../data/models/race_session.dart';
import '../data/rc_race_repository.dart';
import '../data/rc_race_repository_domain.dart';

final rcRaceRepositoryProvider = Provider<RcRaceRepository>((ref) {
  if (!AppConfig.useSupabase) return FirestoreRcRaceRepository();
  final club = ref.watch(currentClubProvider).value;
  if (club == null) throw StateError('Sign in to a club to run races');
  return DomainRcRaceRepository(
    clubId: club.id,
    events: ref.watch(raceEventRepositoryProvider),
    courses: ref.watch(courseRepositoryProvider),
    broadcasts: ref.watch(broadcastRepositoryProvider),
  );
});

final todaysSessionProvider = StreamProvider.autoDispose<RaceSession?>((ref) {
  // Both repositories capture the local date when the stream is created.
  final now = DateTime.now();
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  final rollover = Timer(tomorrow.difference(now), () => ref.invalidateSelf());
  ref.onDispose(rollover.cancel);
  if (AppConfig.useSupabase) {
    final club = ref.watch(currentClubProvider);
    if (club.isLoading) return const Stream.empty();
    if (club.hasError || club.value == null) {
      return Stream.error(
        club.error ?? StateError('Sign in to a club to run races'),
      );
    }
  }
  return ref.watch(rcRaceRepositoryProvider).watchTodaysSession();
});

final sessionByIdProvider = StreamProvider.family<RaceSession?, String>((
  ref,
  eventId,
) {
  return ref.watch(rcRaceRepositoryProvider).watchSession(eventId);
});

final finalizedSessionsProvider = FutureProvider<List<RaceSession>>((ref) {
  return ref.watch(rcRaceRepositoryProvider).getFinalizedSessions();
});
