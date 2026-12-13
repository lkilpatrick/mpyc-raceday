import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:mpyc_raceday/core/app_config.dart';
import 'package:mpyc_raceday/core/backend_providers.dart';
import 'package:raceday_ui/raceday_ui.dart';

/// Default map viewport for the current club's racing area.
class ClubMapConfig {
  const ClubMapConfig({
    required this.center,
    this.zoom = 13.0,
  });

  static const mpycDefault = ClubMapConfig(
    center: LatLng(36.625, -121.89),
    zoom: 13.0,
  );

  final LatLng center;
  final double zoom;

  /// Computes a geographic centroid from any non-null `(lat, lon)` pairs.
  static LatLng? centroid(Iterable<({double? lat, double? lon})> points) {
    var sumLat = 0.0;
    var sumLon = 0.0;
    var count = 0;
    for (final p in points) {
      if (p.lat == null || p.lon == null) continue;
      sumLat += p.lat!;
      sumLon += p.lon!;
      count++;
    }
    if (count == 0) return null;
    return LatLng(sumLat / count, sumLon / count);
  }
}

final clubBrandingSettingsProvider =
    StreamProvider<Map<String, Object?>?>((ref) async* {
      final club = await ref.watch(currentClubProvider.future);
      if (club == null) {
        yield null;
        return;
      }
      yield* ref.watch(clubRepositoryProvider).watchSetting(club.id, 'branding');
    });

final clubRaceSettingsProvider =
    StreamProvider<Map<String, Object?>?>((ref) async* {
      final club = await ref.watch(currentClubProvider.future);
      if (club == null) {
        yield null;
        return;
      }
      yield* ref.watch(clubRepositoryProvider).watchSetting(club.id, 'race');
    });

/// Live map center & default zoom from `club_settings` (`race`), falling back
/// to MPYC's Monterey Bay area when unset.
final clubMapConfigProvider = Provider<ClubMapConfig>((ref) {
  final settings = ref.watch(clubRaceSettingsProvider).value;
  final lat = (settings?['mapCenterLat'] as num?)?.toDouble();
  final lon = (settings?['mapCenterLon'] as num?)?.toDouble();
  final zoom = (settings?['mapDefaultZoom'] as num?)?.toDouble();
  if (lat != null && lon != null) {
    return ClubMapConfig(
      center: LatLng(lat, lon),
      zoom: (zoom ?? 13.0).clamp(8.0, 18.0),
    );
  }
  return ClubMapConfig.mpycDefault;
});

/// Club branding layered from:
/// 1. `club_settings` (`branding`) saved in Admin -> System Settings
/// 2. `clubs` row (`name`, `short_name`)
/// 3. Build-time `--dart-define` values (`AppConfig`)
final clubBrandingProvider = Provider<ClubBranding>((ref) {
  final club = ref.watch(currentClubProvider).value;
  final settings = ref.watch(clubBrandingSettingsProvider).value;

  String pick(String? a, String? b, String c) {
    if (a != null && a.trim().isNotEmpty) return a.trim();
    if (b != null && b.trim().isNotEmpty) return b.trim();
    return c;
  }

  final clubName = pick(
    settings?['clubName'] as String?,
    club?.name,
    AppConfig.clubName,
  );
  final shortName = pick(
    settings?['shortName'] as String?,
    club?.shortName,
    AppConfig.shortName,
  );

  return ClubBranding.fromJson({
    'club_name': clubName,
    'short_name': shortName,
    'primary': const String.fromEnvironment('CLUB_PRIMARY'),
    'secondary': const String.fromEnvironment('CLUB_SECONDARY'),
    'accent': const String.fromEnvironment('CLUB_ACCENT'),
    'logo_asset': const String.fromEnvironment(
      'CLUB_LOGO',
      defaultValue: 'assets/images/burgee.png',
    ),
  });
});
