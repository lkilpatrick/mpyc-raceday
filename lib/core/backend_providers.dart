import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpyc_raceday/core/app_config.dart';
import 'package:mpyc_raceday/core/weather_feed.dart';
import 'package:raceday_backend_supabase/raceday_backend_supabase.dart';
import 'package:raceday_domain/data.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show Supabase, SupabaseClient;

/// The one place the app chooses a backend. Screens and controllers depend
/// on the raceday_domain interfaces below, never on Supabase directly, so a
/// test overrides these providers with fakes and another backend would only
/// change this file.

final supabaseClientProvider = Provider<SupabaseClient>(
  (ref) => Supabase.instance.client,
);

final authServiceProvider = Provider<AuthService>(
  (ref) => SupabaseAuthService(
    ref.watch(supabaseClientProvider),
    emailRedirectTo: AppConfig.authOrigin,
  ),
);

/// Signed-in user, or null when signed out.
final authUserProvider = StreamProvider<AuthUser?>((ref) async* {
  final auth = ref.watch(authServiceProvider);
  yield auth.currentUser;
  yield* auth.authStateChanges();
});

final fileStorageProvider = Provider<FileStorage>(
  (ref) => SupabaseFileStorage(ref.watch(supabaseClientProvider)),
);

final functionsClientProvider = Provider<FunctionsClient>(
  (ref) => SupabaseFunctionsClient(ref.watch(supabaseClientProvider)),
);

// Repositories ---------------------------------------------------------------

Provider<T> _repo<T>(T Function(SupabaseClient db) build) =>
    Provider<T>((ref) => build(ref.watch(supabaseClientProvider)));

final clubRepositoryProvider = _repo<ClubRepository>(
  SupabaseClubRepository.new,
);
final memberRepositoryProvider = _repo<MemberRepository>(
  SupabaseMemberRepository.new,
);
final boatRepositoryProvider = _repo<BoatRepository>(
  SupabaseBoatRepository.new,
);
final courseRepositoryProvider = _repo<CourseRepository>(
  SupabaseCourseRepository.new,
);
final raceEventRepositoryProvider = _repo<RaceEventRepository>(
  SupabaseRaceEventRepository.new,
);
final raceStartRepositoryProvider = _repo<RaceStartRepository>(
  SupabaseRaceStartRepository.new,
);
final checkinRepositoryProvider = _repo<CheckinRepository>(
  SupabaseCheckinRepository.new,
);
final finishRecordRepositoryProvider = _repo<FinishRecordRepository>(
  SupabaseFinishRecordRepository.new,
);
final broadcastRepositoryProvider = _repo<BroadcastRepository>(
  SupabaseBroadcastRepository.new,
);
final chatRepositoryProvider = _repo<ChatRepository>(
  SupabaseChatRepository.new,
);
final trackingRepositoryProvider = _repo<TrackingRepository>(
  SupabaseTrackingRepository.new,
);
final incidentRepositoryProvider = _repo<IncidentRepository>(
  SupabaseIncidentRepository.new,
);
final checklistRepositoryProvider = _repo<ChecklistRepository>(
  SupabaseChecklistRepository.new,
);
final maintenanceRepositoryProvider = _repo<MaintenanceRepository>(
  SupabaseMaintenanceRepository.new,
);
/// Shared poller for the club Worker's live station feed.
final weatherFeedProvider = Provider<WeatherFeed>((ref) => WeatherFeed());

final weatherRepositoryProvider = Provider<WeatherRepository>(
  (ref) => FeedWeatherRepository(
    SupabaseWeatherRepository(ref.watch(supabaseClientProvider)),
    ref.watch(weatherFeedProvider),
  ),
);
final profileRepositoryProvider = _repo<ProfileRepository>(
  SupabaseProfileRepository.new,
);
final auditRepositoryProvider = _repo<AuditRepository>(
  SupabaseAuditRepository.new,
);
final pushTokenRepositoryProvider = _repo<PushTokenRepository>(
  SupabasePushTokenRepository.new,
);

// Current club ---------------------------------------------------------------

/// The club this build serves (AppConfig.clubSlug). Club data is readable
/// only by members, so this is null until a member signs in.
final currentClubProvider = FutureProvider<Club?>((ref) async {
  final user = await ref.watch(authUserProvider.future);
  if (user == null) return null;
  return ref.watch(clubRepositoryProvider).getClubBySlug(AppConfig.clubSlug);
});

/// The signed-in user's roles in the current club (empty when not a member).
final currentRolesProvider = FutureProvider<Set<AppRole>>((ref) async {
  final club = await ref.watch(currentClubProvider.future);
  if (club == null) return const {};
  final memberships = await ref.watch(clubRepositoryProvider).myMemberships();
  return memberships.where((m) => m.clubId == club.id).firstOrNull?.roles ??
      const {};
});
