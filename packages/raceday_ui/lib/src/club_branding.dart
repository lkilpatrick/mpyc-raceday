import 'package:flutter/material.dart';

/// A club's identity and brand colours. Everything club-specific that the
/// UI shows comes from here, so a new club is a new [ClubBranding], not a
/// code change.
@immutable
class ClubBranding {
  const ClubBranding({
    required this.clubName,
    required this.shortName,
    required this.primary,
    required this.primaryDark,
    required this.secondary,
    required this.accent,
    this.surface = const Color(0xFFF5F5F0),
    this.divider = const Color(0xFFE0DDD5),
    this.logoAsset,
    this.sidebar,
    this.sidebarSelected,
  });

  /// Monterey Peninsula Yacht Club, the first club on RaceDay.
  static const mpyc = ClubBranding(
    clubName: 'Monterey Peninsula Yacht Club',
    shortName: 'MPYC',
    primary: Color(0xFF1B3A5C), // navy
    primaryDark: Color(0xFF0F2440),
    secondary: Color(0xFFCF4520), // bear-flag red
    accent: Color(0xFFC9A94E), // burgee gold
    logoAsset: 'assets/images/burgee.png',
    sidebar: Color(0xFF152E4A),
    sidebarSelected: Color(0xFF1F4268),
  );

  final String clubName;

  /// Short name used in titles, e.g. "MPYC".
  final String shortName;

  final Color primary;
  final Color primaryDark;
  final Color secondary;
  final Color accent;
  final Color surface;
  final Color divider;

  /// Asset path of the club burgee or logo, if any.
  final String? logoAsset;

  /// Web sidebar colours; derived from [primary] when null.
  final Color? sidebar;
  final Color? sidebarSelected;

  String get appTitle => '$shortName Race Day';
  String get adminTitle => '$shortName Admin';

  /// Builds branding from a club settings row (hex colours like `#1B3A5C`).
  /// Missing or invalid values fall back to [fallback].
  factory ClubBranding.fromJson(
    Map<String, Object?> json, {
    ClubBranding fallback = mpyc,
  }) {
    Color color(String key, Color orElse) {
      final v = json[key];
      if (v is! String) return orElse;
      final hex = v.replaceFirst('#', '');
      final parsed = int.tryParse(hex.length == 6 ? 'FF$hex' : hex, radix: 16);
      return parsed == null ? orElse : Color(parsed);
    }

    String text(String key, String orElse) {
      final v = json[key];
      return v is String && v.trim().isNotEmpty ? v.trim() : orElse;
    }

    return ClubBranding(
      clubName: text('club_name', fallback.clubName),
      shortName: text('short_name', fallback.shortName),
      primary: color('primary', fallback.primary),
      primaryDark: color('primary_dark', fallback.primaryDark),
      secondary: color('secondary', fallback.secondary),
      accent: color('accent', fallback.accent),
      surface: color('surface', fallback.surface),
      divider: color('divider', fallback.divider),
      logoAsset: json['logo_asset'] as String? ?? fallback.logoAsset,
      sidebar: json.containsKey('sidebar')
          ? color('sidebar', fallback.sidebar ?? fallback.primaryDark)
          : fallback.sidebar,
      sidebarSelected: json.containsKey('sidebar_selected')
          ? color(
              'sidebar_selected',
              fallback.sidebarSelected ?? fallback.primary,
            )
          : fallback.sidebarSelected,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ClubBranding &&
      other.clubName == clubName &&
      other.shortName == shortName &&
      other.primary == primary &&
      other.primaryDark == primaryDark &&
      other.secondary == secondary &&
      other.accent == accent &&
      other.surface == surface &&
      other.divider == divider &&
      other.logoAsset == logoAsset &&
      other.sidebar == sidebar &&
      other.sidebarSelected == sidebarSelected;

  @override
  int get hashCode => Object.hash(
    clubName,
    shortName,
    primary,
    primaryDark,
    secondary,
    accent,
    surface,
    divider,
    logoAsset,
    sidebar,
    sidebarSelected,
  );
}
