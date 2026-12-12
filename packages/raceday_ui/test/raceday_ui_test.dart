import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:raceday_ui/raceday_ui.dart';

void main() {
  const other = ClubBranding(
    clubName: 'Example Sailing Club',
    shortName: 'ESC',
    primary: Color(0xFF004466),
    primaryDark: Color(0xFF002233),
    secondary: Color(0xFFAA0000),
    accent: Color(0xFFFFCC00),
  );

  test('theme follows the club branding', () {
    final theme = buildRaceDayTheme(other);
    expect(theme.colorScheme.primary, other.primary);
    expect(theme.appBarTheme.backgroundColor, other.primary);
    expect(theme.extension<RaceDayColors>()!.accent, other.accent);
  });

  test('dark theme keeps brand colours and has dark neutrals', () {
    final theme = buildRaceDayTheme(other, brightness: Brightness.dark);
    expect(theme.brightness, Brightness.dark);
    expect(theme.extension<RaceDayColors>()!.primary, other.primary);
    expect(theme.extension<RaceDayColors>()!.surface, const Color(0xFF1E1E1E));
  });

  test('MPYC branding matches the original app colours', () {
    final theme = buildRaceDayTheme(ClubBranding.mpyc);
    expect(theme.colorScheme.primary, const Color(0xFF1B3A5C));
    expect(theme.scaffoldBackgroundColor, const Color(0xFFF5F5F0));
    expect(ClubBranding.mpyc.appTitle, 'MPYC Race Day');
  });

  test('fromJson parses hex colours and falls back on bad values', () {
    final b = ClubBranding.fromJson({
      'club_name': 'Example Sailing Club',
      'short_name': 'ESC',
      'primary': '#004466',
      'accent': 'not a colour',
    });
    expect(b.shortName, 'ESC');
    expect(b.primary, const Color(0xFF004466));
    expect(b.accent, ClubBranding.mpyc.accent);
  });

  testWidgets('context.raceColors reads the theme extension', (tester) async {
    late RaceDayColors seen;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildRaceDayTheme(other),
        home: Builder(
          builder: (context) {
            seen = context.raceColors;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(seen.primary, other.primary);
  });
}
