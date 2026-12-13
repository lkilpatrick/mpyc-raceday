import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mpyc_raceday/bootstrap.dart';
import 'package:mpyc_raceday/main_mobile.dart';
import 'package:mpyc_raceday/main_web.dart' as web;

/// Default entrypoint for plain `flutter run`: picks the web admin or the
/// mobile app at runtime. Release builds should use `main_web.dart` or
/// `main_mobile.dart` so each bundle only contains its own screens.
Future<void> main() => kIsWeb ? web.main() : bootstrap(const MpycRacedayApp());

class MpycRacedayApp extends StatelessWidget {
  const MpycRacedayApp({super.key});

  @override
  Widget build(BuildContext context) =>
      kIsWeb ? const web.WebApp() : const MobileApp();
}
