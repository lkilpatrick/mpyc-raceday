/// Turns the `route` field of a push payload into a safe in-app location.
///
/// Only relative app paths built from known first segments are accepted, so a
/// payload can never send the app to an arbitrary URL or an unknown screen.
const pushRoutePrefixes = <String>{
  'home',
  'crew-home',
  'skipper-home',
  'rc-home',
  'onshore-home',
  'skipper-race',
  'rc-race',
  'courses',
  'schedule',
  'incidents',
  'maintenance',
  'weather',
  'live-wind',
  'race-live-delayed',
  'checkin',
};

String? safePushRoute(Object? raw) {
  if (raw is! String || raw.length > 200) return null;
  final uri = Uri.tryParse(raw);
  if (uri == null ||
      uri.hasScheme ||
      uri.hasAuthority ||
      uri.hasQuery ||
      uri.hasFragment ||
      !raw.startsWith('/')) {
    return null;
  }
  final segments = uri.pathSegments;
  if (segments.isEmpty || !pushRoutePrefixes.contains(segments.first)) {
    return null;
  }
  final ok = segments.every((s) => RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(s));
  return ok ? '/${segments.join('/')}' : null;
}
