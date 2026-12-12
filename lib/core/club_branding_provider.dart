import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpyc_raceday/core/app_config.dart';
import 'package:raceday_ui/raceday_ui.dart';

final clubBrandingProvider = Provider<ClubBranding>(
  (ref) => ClubBranding.fromJson({
    'club_name': AppConfig.clubName,
    'short_name': AppConfig.shortName,
    'primary': const String.fromEnvironment('CLUB_PRIMARY'),
    'secondary': const String.fromEnvironment('CLUB_SECONDARY'),
    'accent': const String.fromEnvironment('CLUB_ACCENT'),
    'logo_asset': const String.fromEnvironment(
      'CLUB_LOGO',
      defaultValue: AppConfig.clubSlug == 'mpyc'
          ? 'assets/images/burgee.png'
          : '',
    ),
  }),
);
