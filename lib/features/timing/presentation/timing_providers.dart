import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_config.dart';
import '../../../core/backend_providers.dart';
import '../data/models/timing_models.dart';
import '../data/timing_repository_impl.dart';
import '../data/timing_repository_supabase.dart';
import '../domain/signal_controller.dart';
import '../domain/timing_repository.dart';

final timingRepositoryProvider = Provider<TimingRepository>((ref) {
  if (!AppConfig.useSupabase) return TimingRepositoryImpl();
  final club = ref.watch(currentClubProvider).value;
  if (club == null) throw StateError('Sign in to a club to use timing');
  return DomainTimingRepository(
    clubId: club.id,
    starts: ref.watch(raceStartRepositoryProvider),
    finishes: ref.watch(finishRecordRepositoryProvider),
    boats: ref.watch(boatRepositoryProvider),
  );
});

final signalControllerProvider = Provider<SignalController>((ref) {
  return ManualSignalController();
});

final raceStartsProvider = StreamProvider.family<List<RaceStart>, String>((
  ref,
  eventId,
) {
  return ref.watch(timingRepositoryProvider).watchRaceStarts(eventId);
});

final raceStartByIdProvider = StreamProvider.family<RaceStart?, String>((
  ref,
  raceStartId,
) {
  return ref.watch(timingRepositoryProvider).watchRaceStartById(raceStartId);
});

final finishRecordsProvider = StreamProvider.family<List<FinishRecord>, String>(
  (ref, raceStartId) {
    return ref.watch(timingRepositoryProvider).watchFinishRecords(raceStartId);
  },
);

final handicapRatingsProvider = FutureProvider<List<HandicapRating>>((ref) {
  return ref.watch(timingRepositoryProvider).getHandicapRatings();
});
