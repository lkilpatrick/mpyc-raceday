import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:raceday_domain/data.dart';

import 'backend_providers.dart';
import 'clock.dart';

/// Shared read models for the skipper, crew, viewer and home screens.
///
/// Screens watch these instead of querying the backend directly, so the
/// backend stays behind the domain repositories in [backend_providers].

/// The signed-in Supabase user id, or null.
final currentUidProvider = Provider<String?>(
  (ref) => ref.watch(authUserProvider).value?.id,
);

/// The current club id, or null until the member's club has loaded.
final currentClubIdProvider = Provider<String?>(
  (ref) => ref.watch(currentClubProvider).value?.id,
);

Stream<T> _withClub<T>(Ref ref, Stream<T> Function(String clubId) build) {
  final club = ref.watch(currentClubProvider);
  if (club.isLoading) return const Stream.empty();
  final id = club.value?.id;
  if (id == null) {
    return Stream.error(club.error ?? StateError('Not signed in to a club'));
  }
  return build(id);
}

/// Today's events for the club, earliest first.
final todaysEventsProvider = StreamProvider.autoDispose<List<RaceEvent>>((ref) {
  refreshAtMidnight(ref);
  return _withClub(
    ref,
    (clubId) =>
        ref.watch(raceEventRepositoryProvider).watchTodaysEvents(clubId),
  );
});

/// The first of today's events, or null when there is no racing today.
final todaysEventProvider = Provider.autoDispose<AsyncValue<RaceEvent?>>(
  (ref) => ref
      .watch(todaysEventsProvider)
      .whenData((events) => events.isEmpty ? null : events.first),
);

final raceEventProvider = StreamProvider.autoDispose.family<RaceEvent?, String>(
  (ref, eventId) => ref.watch(raceEventRepositoryProvider).watchEvent(eventId),
);

/// Makes [ref] start its stream over whenever the race moves to another
/// status. Supabase realtime does not deliver deletes to a filtered stream,
/// so after a reset (or a cancel on another phone) lists of check-ins,
/// starts or boat positions would otherwise keep rows that are gone.
void refreshOnRaceStatus(Ref ref, String eventId) {
  ref.watch(
    raceEventProvider(eventId).select((e) => e.value?.sessionStatus),
  );
}

/// Events from the last [days] days (default 60), newest first.
final recentEventsProvider = StreamProvider.autoDispose<List<RaceEvent>>((ref) {
  final now = DateTime.now();
  return _withClub(
    ref,
    (clubId) => ref
        .watch(raceEventRepositoryProvider)
        .watchEvents(
          clubId,
          from: now.subtract(const Duration(days: 60)),
          to: now.add(const Duration(days: 1)),
        )
        .map((e) => e.reversed.toList()),
  );
});

/// Recent events whose results are in review or final, newest first.
final resultEventsProvider = Provider.autoDispose<AsyncValue<List<RaceEvent>>>(
  (ref) => ref
      .watch(recentEventsProvider)
      .whenData(
        (events) => events
            .where(
              (e) =>
                  e.sessionStatus == RaceSessionStatus.review ||
                  e.sessionStatus == RaceSessionStatus.finalized,
            )
            .toList(),
      ),
);

final eventStartsProvider = StreamProvider.autoDispose
    .family<List<RaceStart>, String>(
      (ref, eventId) =>
          ref.watch(raceStartRepositoryProvider).watchStarts(eventId),
    );

final eventBoatCheckinsProvider = StreamProvider.autoDispose
    .family<List<BoatCheckin>, String>(
      (ref, eventId) =>
          ref.watch(checkinRepositoryProvider).watchCheckins(eventId),
    );

/// The signed-in skipper's check-in for [eventId], or null.
final myCheckinProvider = Provider.autoDispose
    .family<AsyncValue<BoatCheckin?>, String>((ref, eventId) {
      final uid = ref.watch(currentUidProvider);
      return ref.watch(eventBoatCheckinsProvider(eventId)).whenData((all) {
        for (final c in all) {
          if (uid != null && (c.skipperUserId == uid || c.checkedInBy == uid)) {
            return c;
          }
        }
        return null;
      });
    });

final finishesForStartProvider = StreamProvider.autoDispose
    .family<List<FinishRecord>, String>(
      (ref, raceStartId) => ref
          .watch(finishRecordRepositoryProvider)
          .watchFinishesForStart(raceStartId),
    );

final eventFinishesProvider = StreamProvider.autoDispose
    .family<List<FinishRecord>, String>(
      (ref, eventId) =>
          ref.watch(finishRecordRepositoryProvider).watchFinishes(eventId),
    );

/// The signed-in user's race-day profile (boat and position) in this club.
final myProfileProvider = StreamProvider.autoDispose<UserProfile?>(
  (ref) => _withClub(
    ref,
    (clubId) => ref.watch(profileRepositoryProvider).watchMyProfile(clubId),
  ),
);

/// Active boats in the club fleet, by sail number.
final activeBoatsProvider = StreamProvider.autoDispose<List<Boat>>(
  (ref) => _withClub(
    ref,
    (clubId) => ref
        .watch(boatRepositoryProvider)
        .watchBoats(clubId)
        .map(
          (b) => [...b]..sort((x, y) => x.sailNumber.compareTo(y.sailNumber)),
        ),
  ),
);

/// The club's primary weather station reading, or the first one.
final primaryStationProvider = StreamProvider.autoDispose<StationReading?>(
  (ref) => _withClub(
    ref,
    (clubId) =>
        ref.watch(weatherRepositoryProvider).watchStations(clubId).map((s) {
          if (s.isEmpty) return null;
          return s.firstWhere((r) => r.isPrimary, orElse: () => s.first);
        }),
  ),
);

/// A course's display name ("Course 7"), or null.
final courseNameProvider = FutureProvider.autoDispose.family<String?, String>((
  ref,
  courseId,
) async {
  final course = await ref.watch(courseRepositoryProvider).getCourse(courseId);
  if (course == null) return null;
  return course.name.isNotEmpty ? course.name : course.courseNumber;
});

/// The boat the signed-in user sails on: the boat on their race-day
/// profile, else the fleet boat matching their member sail number.
final myBoatIdProvider = FutureProvider.autoDispose<String?>((ref) async {
  final club = await ref.watch(currentClubProvider.future);
  if (club == null) return null;
  final profile = await ref.watch(myProfileProvider.future);
  final fromProfile = profile?.boatId;
  if (fromProfile != null && fromProfile.isNotEmpty) return fromProfile;
  final member = await ref
      .watch(memberRepositoryProvider)
      .watchMyMember(club.id)
      .first;
  final sail = member?.sailNumber?.trim();
  if (sail == null || sail.isEmpty) return null;
  final boat = await ref
      .watch(boatRepositoryProvider)
      .findBySailNumber(club.id, sail);
  return boat?.id;
});

final boatChatProvider = StreamProvider.autoDispose
    .family<List<ChatMessage>, String>(
      (ref, boatId) => ref.watch(chatRepositoryProvider).watchBoatChat(boatId),
    );

/// The next event from today on (today's included), or null.
final nextEventProvider = StreamProvider.autoDispose<RaceEvent?>((ref) {
  refreshAtMidnight(ref);
  final now = ref.watch(clockProvider)();
  return _withClub(
    ref,
    (clubId) => ref
        .watch(raceEventRepositoryProvider)
        .watchEvents(
          clubId,
          from: DateTime(now.year, now.month, now.day),
          to: DateTime(now.year + 1, now.month, now.day),
        )
        .map((events) => events.where((e) => !isFyiOnly(e.name)).firstOrNull),
  );
});

/// The next [3] events from now on.
final nextEventsProvider = StreamProvider.autoDispose<List<RaceEvent>>((ref) {
  refreshAtMidnight(ref);
  final now = ref.watch(clockProvider)();
  return _withClub(
    ref,
    (clubId) => ref
        .watch(raceEventRepositoryProvider)
        .watchEvents(clubId, from: now, to: now.add(const Duration(days: 365)))
        .map((e) => e.take(3).toList()),
  );
});

/// The two most recent past events, newest first.
final pastEventsProvider = Provider.autoDispose<AsyncValue<List<RaceEvent>>>((
  ref,
) {
  final now = DateTime.now();
  return ref
      .watch(recentEventsProvider)
      .whenData(
        (e) => e.where((x) => x.eventDate.isBefore(now)).take(2).toList(),
      );
});

/// The latest fleet broadcasts, newest first.
final recentBroadcastsProvider =
    StreamProvider.autoDispose<List<FleetBroadcast>>(
      (ref) => _withClub(
        ref,
        (clubId) => ref
            .watch(broadcastRepositoryProvider)
            .watchBroadcasts(clubId, limit: 5),
      ),
    );

/// A displayable URL for a stored file reference: an http(s) URL as is, or
/// `bucket/path` in Supabase Storage as a signed URL.
Future<String?> resolveStoredFileUrl(FileStorage storage, String stored) async {
  if (stored.isEmpty) return null;
  if (stored.startsWith('http')) return stored;
  final slash = stored.indexOf('/');
  if (slash <= 0) return null;
  final uri = await storage.signedUrl(
    stored.substring(0, slash),
    stored.substring(slash + 1),
  );
  return uri.toString();
}

/// [resolveStoredFileUrl] for widgets.
final storedFileUrlProvider = FutureProvider.autoDispose
    .family<String?, String>(
      (ref, stored) =>
          resolveStoredFileUrl(ref.watch(fileStorageProvider), stored),
    );
