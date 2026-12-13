import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpyc_raceday/app.dart';
import 'package:mpyc_raceday/bootstrap.dart';
import 'package:mpyc_raceday/core/club_branding_provider.dart';
import 'package:mpyc_raceday/web/web_router.dart';
import 'package:raceday_ui/raceday_ui.dart';

/// Web admin entrypoint: `flutter build web -t lib/main_web.dart`.
Future<void> main() =>
    bootstrap(WebApp(location: initialWebLocation(Uri.base)));

/// Capture the browser route before the temporary sign-in MaterialApp
/// replaces the hash. Authentication callbacks never become router paths.
String initialWebLocation(Uri uri) {
  final fragment = uri.fragment;
  if (!fragment.startsWith('/') ||
      fragment.startsWith('//') ||
      fragment == '/' ||
      uri.queryParameters.containsKey('recovery') ||
      uri.queryParameters.containsKey('reset')) {
    return '/dashboard';
  }
  final route = Uri.tryParse(fragment);
  if (route == null || route.hasAuthority || route.hasScheme) {
    return '/dashboard';
  }
  return route.toString();
}

final _routerProvider = Provider.autoDispose.family((ref, String location) {
  final router = createWebRouter(location);
  ref.onDispose(router.dispose);
  return router;
});

class WebApp extends ConsumerWidget {
  const WebApp({super.key, this.location = '/dashboard'});

  final String location;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final branding = ref.watch(clubBrandingProvider);
    return RaceDayApp(
      router: ref.watch(_routerProvider(location)),
      title: branding.appTitle,
      theme: buildRaceDayTheme(branding, dense: true),
    );
  }
}
