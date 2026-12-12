import 'package:flutter/material.dart';
import 'package:mpyc_raceday/app.dart';
import 'package:mpyc_raceday/bootstrap.dart';
import 'package:mpyc_raceday/core/theme.dart';
import 'package:mpyc_raceday/web/web_router.dart';

/// Web admin entrypoint: `flutter build web -t lib/main_web.dart`.
Future<void> main() => bootstrap(const WebApp());

class WebApp extends StatelessWidget {
  const WebApp({super.key});

  @override
  Widget build(BuildContext context) {
    return RaceDayApp(router: webRouter, theme: AppTheme.webTheme);
  }
}
