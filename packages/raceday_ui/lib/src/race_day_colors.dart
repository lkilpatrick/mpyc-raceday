import 'package:flutter/material.dart';

import 'club_branding.dart';

/// Semantic colour tokens. Screens ask for a meaning ("danger", "prep
/// flag", "muted text"), never a raw colour, so branding and dark mode
/// apply everywhere.
@immutable
class RaceDayColors extends ThemeExtension<RaceDayColors> {
  const RaceDayColors({
    required this.primary,
    required this.primaryDark,
    required this.secondary,
    required this.accent,
    required this.surface,
    required this.divider,
    required this.sidebarBackground,
    required this.sidebarSelected,
    required this.onBrand,
    required this.success,
    required this.warning,
    required this.danger,
    required this.info,
    required this.textMuted,
    required this.textSubtle,
    required this.border,
    required this.classFlag,
    required this.prepFlag,
    required this.recallFlag,
    required this.racing,
    required this.raceClockBackground,
    required this.finalCountdownBackground,
    required this.racingBackground,
  });

  /// Tokens for [branding] in light mode.
  factory RaceDayColors.light(ClubBranding branding) => RaceDayColors(
    primary: branding.primary,
    primaryDark: branding.primaryDark,
    secondary: branding.secondary,
    accent: branding.accent,
    surface: branding.surface,
    divider: branding.divider,
    sidebarBackground:
        branding.sidebar ??
        Color.lerp(branding.primaryDark, branding.primary, 0.3)!,
    sidebarSelected:
        branding.sidebarSelected ??
        Color.lerp(branding.primary, Colors.white, 0.08)!,
    onBrand: Colors.white,
    success: Colors.green,
    warning: Colors.orange,
    danger: Colors.red,
    info: Colors.blue,
    textMuted: Colors.grey,
    textSubtle: Colors.grey.shade400,
    border: Colors.grey.shade300,
    classFlag: Colors.yellow,
    prepFlag: Colors.blue,
    recallFlag: Colors.yellow.shade700,
    racing: Colors.green,
    raceClockBackground: const Color(0xFF0D1B2A),
    finalCountdownBackground: Colors.red.shade900,
    racingBackground: Colors.green.shade900,
  );

  /// Tokens for [branding] in dark mode.
  factory RaceDayColors.dark(ClubBranding branding) =>
      RaceDayColors.light(branding).copyWith(
        surface: const Color(0xFF1E1E1E),
        divider: Colors.grey.shade800,
        success: Colors.green.shade400,
        warning: Colors.orange.shade300,
        danger: Colors.red.shade300,
        info: Colors.blue.shade300,
        textMuted: Colors.grey.shade400,
        textSubtle: Colors.grey.shade600,
        border: Colors.grey.shade700,
      );

  // Brand
  final Color primary;
  final Color primaryDark;
  final Color secondary;
  final Color accent;
  final Color surface;
  final Color divider;
  final Color sidebarBackground;
  final Color sidebarSelected;

  /// Text and icons on brand-coloured backgrounds.
  final Color onBrand;

  // Status
  final Color success;
  final Color warning;
  final Color danger;
  final Color info;

  // Neutrals
  final Color textMuted;
  final Color textSubtle;
  final Color border;

  // Race signals (RRS flags) and the RC race clock
  final Color classFlag;
  final Color prepFlag;
  final Color recallFlag;
  final Color racing;
  final Color raceClockBackground;
  final Color finalCountdownBackground;
  final Color racingBackground;

  @override
  RaceDayColors copyWith({
    Color? primary,
    Color? primaryDark,
    Color? secondary,
    Color? accent,
    Color? surface,
    Color? divider,
    Color? sidebarBackground,
    Color? sidebarSelected,
    Color? onBrand,
    Color? success,
    Color? warning,
    Color? danger,
    Color? info,
    Color? textMuted,
    Color? textSubtle,
    Color? border,
    Color? classFlag,
    Color? prepFlag,
    Color? recallFlag,
    Color? racing,
    Color? raceClockBackground,
    Color? finalCountdownBackground,
    Color? racingBackground,
  }) => RaceDayColors(
    primary: primary ?? this.primary,
    primaryDark: primaryDark ?? this.primaryDark,
    secondary: secondary ?? this.secondary,
    accent: accent ?? this.accent,
    surface: surface ?? this.surface,
    divider: divider ?? this.divider,
    sidebarBackground: sidebarBackground ?? this.sidebarBackground,
    sidebarSelected: sidebarSelected ?? this.sidebarSelected,
    onBrand: onBrand ?? this.onBrand,
    success: success ?? this.success,
    warning: warning ?? this.warning,
    danger: danger ?? this.danger,
    info: info ?? this.info,
    textMuted: textMuted ?? this.textMuted,
    textSubtle: textSubtle ?? this.textSubtle,
    border: border ?? this.border,
    classFlag: classFlag ?? this.classFlag,
    prepFlag: prepFlag ?? this.prepFlag,
    recallFlag: recallFlag ?? this.recallFlag,
    racing: racing ?? this.racing,
    raceClockBackground: raceClockBackground ?? this.raceClockBackground,
    finalCountdownBackground:
        finalCountdownBackground ?? this.finalCountdownBackground,
    racingBackground: racingBackground ?? this.racingBackground,
  );

  @override
  RaceDayColors lerp(RaceDayColors? other, double t) {
    if (other == null) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return RaceDayColors(
      primary: l(primary, other.primary),
      primaryDark: l(primaryDark, other.primaryDark),
      secondary: l(secondary, other.secondary),
      accent: l(accent, other.accent),
      surface: l(surface, other.surface),
      divider: l(divider, other.divider),
      sidebarBackground: l(sidebarBackground, other.sidebarBackground),
      sidebarSelected: l(sidebarSelected, other.sidebarSelected),
      onBrand: l(onBrand, other.onBrand),
      success: l(success, other.success),
      warning: l(warning, other.warning),
      danger: l(danger, other.danger),
      info: l(info, other.info),
      textMuted: l(textMuted, other.textMuted),
      textSubtle: l(textSubtle, other.textSubtle),
      border: l(border, other.border),
      classFlag: l(classFlag, other.classFlag),
      prepFlag: l(prepFlag, other.prepFlag),
      recallFlag: l(recallFlag, other.recallFlag),
      racing: l(racing, other.racing),
      raceClockBackground: l(raceClockBackground, other.raceClockBackground),
      finalCountdownBackground: l(
        finalCountdownBackground,
        other.finalCountdownBackground,
      ),
      racingBackground: l(racingBackground, other.racingBackground),
    );
  }
}

extension RaceDayColorsContext on BuildContext {
  /// The current theme's RaceDay colour tokens.
  RaceDayColors get raceColors =>
      Theme.of(this).extension<RaceDayColors>() ??
      RaceDayColors.light(ClubBranding.mpyc);
}
