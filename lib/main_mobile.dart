import 'package:flutter/material.dart';
import 'package:mpyc_raceday/app.dart';
import 'package:mpyc_raceday/bootstrap.dart';
import 'package:mpyc_raceday/core/theme.dart';
import 'package:mpyc_raceday/mobile/mobile_router.dart';
import 'package:mpyc_raceday/shared/widgets/broadcast_listener.dart';
import 'package:mpyc_raceday/shared/widgets/network_status_banner.dart';

/// Mobile entrypoint: `flutter run -t lib/main_mobile.dart`.
Future<void> main() => bootstrap(const MobileApp());

class MobileApp extends StatelessWidget {
  const MobileApp({super.key});

  @override
  Widget build(BuildContext context) {
    return RaceDayApp(
      router: mobileRouter,
      theme: AppTheme.mobileTheme,
      darkTheme: AppTheme.mobileDarkTheme,
      wrap: (child) =>
          BroadcastListener(child: NetworkStatusBanner(child: child)),
    );
  }
}
