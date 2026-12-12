import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpyc_raceday/app.dart';
import 'package:mpyc_raceday/bootstrap.dart';
import 'package:mpyc_raceday/core/club_branding_provider.dart';
import 'package:mpyc_raceday/web/web_router.dart';
import 'package:raceday_ui/raceday_ui.dart';

/// Web admin entrypoint: `flutter build web -t lib/main_web.dart`.
Future<void> main() => bootstrap(const WebApp());

class WebApp extends ConsumerWidget {
  const WebApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final branding = ref.watch(clubBrandingProvider);
    return RaceDayApp(
      router: webRouter,
      title: branding.appTitle,
      theme: buildRaceDayTheme(branding, dense: true),
    );
  }
}
