import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:raceday_domain/data.dart' show TrackPoint;

import '../../../core/backend_providers.dart';
import '../../../core/race_day_providers.dart';

/// A boat on the RC live map.
class RcBoatPosition {
  const RcBoatPosition({
    required this.lat,
    required this.lon,
    this.sailNumber = '',
    this.boatName = '',
    this.speedKts = 0,
    this.heading,
    this.updatedAt,
    this.source = 'skipper',
  });
  final double lat;
  final double lon;
  final String sailNumber;
  final String boatName;
  final double speedKts;
  final double? heading;
  final DateTime? updatedAt;
  final String source;
}

/// A course mark on the RC live map.
class RcMapMark {
  const RcMapMark({required this.name, required this.lat, required this.lon});
  final String name;
  final double lat;
  final double lon;
}

/// Live fleet positions for the race committee. On Supabase this is the
/// private Broadcast channel plus stored positions (RC only by RLS).
final rcLivePositionsProvider = StreamProvider.autoDispose
    .family<List<RcBoatPosition>, String>((ref, eventId) {
      refreshOnRaceStatus(ref, eventId);
      final club = ref.watch(currentClubProvider).value;
      if (club == null) return Stream.value(const []);
      return ref
          .watch(trackingRepositoryProvider)
          .watchFleetPositions(club.id, eventId)
          .map(
            (l) => [
              for (final p in l)
                RcBoatPosition(
                  lat: p.lat,
                  lon: p.lon,
                  sailNumber: p.sailNumber,
                  boatName: p.boatName,
                  speedKts: p.speedKts ?? 0,
                  heading: p.heading,
                  updatedAt: p.updatedAt,
                  source: p.source,
                ),
            ],
          );
    });

/// The club's course marks that have coordinates.
final rcMarksProvider = StreamProvider.autoDispose<List<RcMapMark>>((ref) {
  final club = ref.watch(currentClubProvider).value;
  if (club == null) return Stream.value(const []);
  return ref
      .watch(courseRepositoryProvider)
      .watchMarks(club.id)
      .map(
        (l) => [
          for (final m in l)
            if (m.latitude != null && m.longitude != null)
              RcMapMark(name: m.name, lat: m.latitude!, lon: m.longitude!),
        ],
      );
});

/// Recent track (last [limit] points) per boat, for trails on the RC map.
/// Polls stored track points; boats come from the live position feed.
final rcTracksProvider = StreamProvider.autoDispose
    .family<Map<String, List<TrackPoint>>, String>((ref, eventId) {
      final club = ref.watch(currentClubProvider).value;
      if (club == null) return Stream.value(const {});
      final tracking = ref.watch(trackingRepositoryProvider);
      const limit = 200;
      Future<Map<String, List<TrackPoint>>> load() async {
        final boats = await tracking
            .watchFleetPositions(club.id, eventId)
            .first;
        final out = <String, List<TrackPoint>>{};
        for (final b in boats) {
          final pts = await tracking.getTrack(eventId, b.boatKey);
          out[b.boatKey] = pts.length > limit
              ? pts.sublist(pts.length - limit)
              : pts;
        }
        return out;
      }

      return Stream<void>.periodic(const Duration(seconds: 10))
          .asyncMap((_) => load())
          .transform(
            StreamTransformer.fromBind((s) async* {
              yield await load();
              yield* s;
            }),
          );
    });
