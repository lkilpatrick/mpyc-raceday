import 'package:flutter/material.dart';

import 'club_branding.dart';
import 'race_day_colors.dart';

/// Builds a RaceDay theme for [branding].
///
/// [dense] is for the web admin (compact density, small tap targets).
ThemeData buildRaceDayTheme(
  ClubBranding branding, {
  bool dense = false,
  Brightness brightness = Brightness.light,
}) {
  final dark = brightness == Brightness.dark;
  final tokens = dark
      ? RaceDayColors.dark(branding)
      : RaceDayColors.light(branding);

  final scheme = dark
      ? ColorScheme.dark(
          primary: branding.primary,
          secondary: branding.secondary,
          surface: tokens.surface,
          error: branding.secondary,
        )
      : ColorScheme.light(
          primary: branding.primary,
          secondary: branding.secondary,
          surface: tokens.surface,
          error: branding.secondary,
        );

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? null : tokens.surface,
    fontFamily: 'Inter',
    visualDensity: dense ? VisualDensity.compact : VisualDensity.standard,
    materialTapTargetSize: dense
        ? MaterialTapTargetSize.shrinkWrap
        : MaterialTapTargetSize.padded,
    extensions: [tokens],
  );

  final cardColor = dark ? Colors.grey.shade900 : Colors.white;
  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: branding.primary,
      foregroundColor: tokens.onBrand,
    ),
    cardTheme: CardThemeData(surfaceTintColor: cardColor, color: cardColor),
    inputDecorationTheme: InputDecorationTheme(
      isDense: dense,
      border: const OutlineInputBorder(),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: branding.accent),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: branding.primary,
        foregroundColor: tokens.onBrand,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: dark ? branding.accent : branding.primary,
      ),
    ),
  );
}
