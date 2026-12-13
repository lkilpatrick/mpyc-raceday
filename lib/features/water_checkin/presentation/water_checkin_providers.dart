import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpyc_raceday/core/backend_providers.dart';
import 'package:mpyc_raceday/core/race_day_providers.dart';

import '../data/water_checkin_service.dart';

final waterCheckinServiceProvider = Provider<WaterCheckinService>(
  (ref) => WaterCheckinService(ref.watch(supabaseClientProvider)),
);

/// Today's on-water / off-water safety check-ins for the current club.
final todaysWaterCheckinsProvider =
    StreamProvider.autoDispose<List<WaterCheckin>>((ref) {
      final clubId = ref.watch(currentClubIdProvider);
      if (clubId == null) return const Stream.empty();
      return ref.watch(waterCheckinServiceProvider).watchTodaysCheckins(clubId);
    });

/// The signed-in user's water check-in record for today, or null.
final myWaterCheckinProvider = Provider.autoDispose<WaterCheckin?>((ref) {
  final uid = ref.watch(currentUidProvider);
  final all = ref.watch(todaysWaterCheckinsProvider).value ?? const [];
  if (uid == null) return null;
  for (final c in all) {
    if (c.userId == uid) return c;
  }
  return null;
});

/// Timestamp of the first on-water check-in for the club today, or null.
final firstWaterCheckinTimeProvider = Provider.autoDispose<DateTime?>((ref) {
  final all = ref.watch(todaysWaterCheckinsProvider).value ?? const [];
  if (all.isEmpty) return null;
  return all.first.checkedInAt;
});
