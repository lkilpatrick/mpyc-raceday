import 'package:flutter/material.dart';
import 'package:raceday_ui/raceday_ui.dart';



/// MPYC brand colours as constants, for code not yet moved to
/// `context.raceColors` (which follows the current club's branding).
class AppColors {
  const AppColors._();

  // MPYC Navy — primary brand color from club website
  static const Color primary = Color(0xFF1B3A5C);
  // Darker navy for sidebar / hover states
  static const Color primaryDark = Color(0xFF0F2440);
  // Bear-flag red from the burgee
  static const Color secondary = Color(0xFFCF4520);
  // Gold accent — from burgee star / club trim
  static const Color accent = Color(0xFFC9A94E);
  // Warm off-white background
  static const Color surface = Color(0xFFF5F5F0);
  // Sidebar background
  static const Color sidebarBg = Color(0xFF152E4A);
  // Sidebar selected item highlight
  static const Color sidebarSelected = Color(0xFF1F4268);
  // Subtle border / divider
  static const Color divider = Color(0xFFE0DDD5);

}



/// App themes for the current default club (MPYC).
///
/// Prefer building themes from `clubBrandingProvider` with
/// `buildRaceDayTheme`, as the entrypoints do.
class AppTheme {
  const AppTheme._();

  static ThemeData get mobileTheme => buildRaceDayTheme(ClubBranding.mpyc);

  static ThemeData get mobileDarkTheme =>
      buildRaceDayTheme(ClubBranding.mpyc, brightness: Brightness.dark);

  static ThemeData get webTheme =>
      buildRaceDayTheme(ClubBranding.mpyc, dense: true);
}
