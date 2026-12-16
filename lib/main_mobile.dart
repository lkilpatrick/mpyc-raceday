import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpyc_raceday/app.dart';
import 'package:mpyc_raceday/bootstrap.dart';
import 'package:mpyc_raceday/core/club_branding_provider.dart';
import 'package:mpyc_raceday/mobile/mobile_router.dart';
import 'package:mpyc_raceday/shared/widgets/broadcast_listener.dart';
import 'package:mpyc_raceday/shared/widgets/network_status_banner.dart';
import 'package:mpyc_raceday/shared/widgets/offline_sync.dart';
import 'package:mpyc_raceday/shared/widgets/push_listener.dart';
import 'package:raceday_ui/raceday_ui.dart';

/// Mobile entrypoint: `flutter run -t lib/main_mobile.dart`.
Future<void> main() => bootstrap(const MobileApp());

class MobileApp extends ConsumerWidget {
  const MobileApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final branding = ref.watch(clubBrandingProvider);
    return RaceDayApp(
      router: mobileRouter,
      title: branding.appTitle,
      theme: buildRaceDayTheme(branding),
      darkTheme: buildRaceDayTheme(branding, brightness: Brightness.dark),
      wrap: (child) => PushListener(
        router: mobileRouter,
        child: BroadcastListener(
          navigatorKey: mobileRouter.routerDelegate.navigatorKey,
          child: OfflineSync(child: NetworkStatusBanner(child: child)),
        ),
      ),
    );
  }
}
