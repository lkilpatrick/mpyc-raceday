import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:raceday_ui/raceday_ui.dart';

/// The current club's branding. MPYC until club settings come from the
/// backend; override this provider to theme the app for another club.
final clubBrandingProvider = Provider<ClubBranding>(
  (ref) => ClubBranding.mpyc,
);
