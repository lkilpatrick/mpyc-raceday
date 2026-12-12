import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:raceday_domain/data.dart';

import 'backend_providers.dart';

/// One-shot snapshot of race-day context for forms (incident reports):
/// today's first event, the primary weather reading and the user's profile.
/// Any part that fails to load is null.
Future<({RaceEvent? event, StationReading? station, UserProfile? profile})>
raceDayLookup(WidgetRef ref) async {
  String? clubId;
  try {
    clubId = (await ref.read(currentClubProvider.future))?.id;
  } catch (_) {}
  if (clubId == null) return (event: null, station: null, profile: null);

  Future<T?> safe<T>(Future<T?> Function() f) async {
    try {
      return await f();
    } catch (_) {
      return null;
    }
  }

  final id = clubId;
  final event = await safe(() async {
    final e = await ref
        .read(raceEventRepositoryProvider)
        .watchTodaysEvents(id)
        .first;
    return e.isEmpty ? null : e.first;
  });
  final station = await safe(() async {
    final s = await ref.read(weatherRepositoryProvider).watchStations(id).first;
    if (s.isEmpty) return null;
    return s.firstWhere((r) => r.isPrimary, orElse: () => s.first);
  });
  final profile = await safe(
    () => ref.read(profileRepositoryProvider).watchMyProfile(id).first,
  );
  return (event: event, station: station, profile: profile);
}
