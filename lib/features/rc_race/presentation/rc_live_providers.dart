import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_config.dart';
import '../../../core/backend_providers.dart';

/// A boat on the RC live map.
class RcBoatPosition {
  const RcBoatPosition({
    required this.lat,
    required this.lon,
    this.sailNumber = '',
    this.boatName = '',
    this.speedKts = 0,
    this.updatedAt,
    this.source = 'skipper',
  });
  final double lat;
  final double lon;
  final String sailNumber;
  final String boatName;
  final double speedKts;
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
      if (AppConfig.useSupabase) {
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
                    updatedAt: p.updatedAt,
                    source: p.source,
                  ),
              ],
            );
      }
      return FirebaseFirestore.instance
          .collection('live_positions')
          .where('eventId', isEqualTo: eventId)
          .snapshots()
          .map(
            (snap) => [
              for (final doc in snap.docs)
                if (doc.data()['lat'] is num && doc.data()['lon'] is num)
                  RcBoatPosition(
                    lat: (doc.data()['lat'] as num).toDouble(),
                    lon: (doc.data()['lon'] as num).toDouble(),
                    sailNumber: doc.data()['sailNumber'] as String? ?? '',
                    boatName: doc.data()['boatName'] as String? ?? '',
                    speedKts:
                        (doc.data()['speedKnots'] as num?)?.toDouble() ?? 0,
                    updatedAt: (doc.data()['updatedAt'] as Timestamp?)
                        ?.toDate(),
                    source: doc.data()['source'] as String? ?? 'skipper',
                  ),
            ],
          );
    });

/// The club's course marks that have coordinates.
final rcMarksProvider = StreamProvider.autoDispose<List<RcMapMark>>((ref) {
  if (AppConfig.useSupabase) {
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
  }
  return FirebaseFirestore.instance
      .collection('marks')
      .snapshots()
      .map(
        (snap) => [
          for (final doc in snap.docs)
            if (doc.data()['lat'] is num && doc.data()['lon'] is num)
              RcMapMark(
                name: doc.data()['name'] as String? ?? doc.id,
                lat: (doc.data()['lat'] as num).toDouble(),
                lon: (doc.data()['lon'] as num).toDouble(),
              ),
        ],
      );
});
