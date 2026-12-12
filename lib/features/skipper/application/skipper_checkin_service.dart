import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:raceday_domain/data.dart';

import '../../../core/backend_providers.dart';

/// What a skipper enters on the check-in screen.
class SkipperCheckinInput {
  const SkipperCheckinInput({
    required this.eventId,
    required this.sailNumber,
    required this.boatName,
    required this.boatClass,
    this.phrfRating,
    this.fleetBoatId,
    this.skipperName = '',
    this.lat,
    this.lon,
    this.heading,
    this.accuracyM,
  });

  final String eventId;
  final String sailNumber;
  final String boatName;
  final String boatClass;
  final int? phrfRating;

  /// The fleet boat the skipper picked, or null for a boat typed in.
  final String? fleetBoatId;
  final String skipperName;
  final double? lat;
  final double? lon;
  final double? heading;
  final double? accuracyM;
}

/// Self check-in for skippers: remembers the boat on the member profile,
/// adds or updates the fleet boat, records the check-in and publishes a
/// first position so RC sees the boat on the map.
class SkipperCheckinService {
  SkipperCheckinService({
    required this.clubId,
    required this.uid,
    required this.members,
    required this.boats,
    required this.checkins,
    required this.tracking,
  });

  final String clubId;
  final String uid;
  final MemberRepository members;
  final BoatRepository boats;
  final CheckinRepository checkins;
  final TrackingRepository tracking;

  /// Returns the new check-in id.
  Future<String> checkIn(SkipperCheckinInput input) async {
    // Remember the boat for next time; a member row may not exist yet.
    try {
      await members.updateMyProfile(
        clubId,
        MemberProfileUpdate(
          boatName: input.boatName,
          sailNumber: input.sailNumber,
          boatClass: input.boatClass,
          phrfRating: input.phrfRating,
        ),
      );
    } catch (_) {}

    final boatId = await _upsertBoat(input);

    final checkinId = await checkins.saveCheckin(
      BoatCheckin(
        id: '',
        clubId: clubId,
        eventId: input.eventId,
        sailNumber: input.sailNumber,
        boatId: boatId,
        skipperUserId: uid,
        boatName: input.boatName,
        skipperName: input.skipperName,
        boatClass: input.boatClass,
        phrfRating: input.phrfRating,
        checkedInAt: DateTime.now(),
        checkedInBy: uid,
        method: CheckinMethod.self,
        lat: input.lat,
        lon: input.lon,
      ),
    );

    if (input.lat != null && input.lon != null) {
      try {
        await tracking.publishLive(
          clubId,
          LivePosition(
            eventId: input.eventId,
            boatKey: uid,
            lat: input.lat!,
            lon: input.lon!,
            boatId: boatId,
            userId: uid,
            sailNumber: input.sailNumber,
            boatName: input.boatName,
            speedKts: 0,
            heading: input.heading,
            accuracyM: input.accuracyM,
            source: 'skipper',
            status: 'checked_in',
            updatedAt: DateTime.now(),
          ),
        );
      } catch (_) {
        // Non-fatal: race mode publishes positions once it starts.
      }
    }
    return checkinId;
  }

  Future<String?> _upsertBoat(SkipperCheckinInput input) async {
    if (input.sailNumber.isEmpty) return input.fleetBoatId;
    try {
      final existing = input.fleetBoatId != null
          ? await boats.getBoat(input.fleetBoatId!)
          : await boats.findBySailNumber(clubId, input.sailNumber);
      final boat =
          existing ??
          Boat(id: '', clubId: clubId, sailNumber: input.sailNumber);
      final changed =
          existing == null ||
          existing.boatName != input.boatName ||
          existing.boatClass != input.boatClass ||
          existing.phrfRating != input.phrfRating;
      if (!changed) return existing.id;
      return await boats.saveBoat(
        Boat(
          id: boat.id,
          clubId: clubId,
          sailNumber: boat.sailNumber,
          boatName: input.boatName,
          ownerName: existing?.ownerName ?? input.skipperName,
          ownerMemberId: boat.ownerMemberId,
          boatClass: input.boatClass,
          fleetId: boat.fleetId,
          phrfRating: input.phrfRating,
          phone: boat.phone,
          email: boat.email,
          isActive: true,
          isRcFleet: boat.isRcFleet,
          raceCount: boat.raceCount,
          lastRacedAt: boat.lastRacedAt,
        ),
      );
    } catch (_) {
      // Only RC/admins may edit the fleet; check-in still goes ahead.
      return input.fleetBoatId;
    }
  }
}

final skipperCheckinServiceProvider = Provider<SkipperCheckinService>((ref) {
  final club = ref.watch(currentClubProvider).value;
  final uid = ref.watch(authUserProvider).value?.id;
  if (club == null || uid == null) {
    throw StateError('Sign in to a club to check in');
  }
  return SkipperCheckinService(
    clubId: club.id,
    uid: uid,
    members: ref.watch(memberRepositoryProvider),
    boats: ref.watch(boatRepositoryProvider),
    checkins: ref.watch(checkinRepositoryProvider),
    tracking: ref.watch(trackingRepositoryProvider),
  );
});
