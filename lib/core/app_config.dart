import 'package:flutter/foundation.dart' show kReleaseMode;

/// Build-time configuration, supplied with `--dart-define` or
/// `--dart-define-from-file=.env`.
///
/// Every value here is compiled into the client and is visible to anyone who
/// has the app or the web bundle. Never add server secrets (such as the
/// Clubspot API key) here; those belong in Supabase Vault or Cloudflare Worker secrets.
abstract final class AppConfig {
  /// OpenWeather API key for supplementary weather data. Empty disables it.
  static const openWeatherApiKey = String.fromEnvironment(
    'OPENWEATHER_API_KEY',
  );

  /// Supabase project URL. The default is the MPYC project; another club's
  /// build points this at its own project.
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: clubSlug != 'mpyc'
        ? ''
        : 'https://gcwmbckpxspesswvxmeh.supabase.co',
  );

  /// Supabase publishable (client) key. Safe to ship: Row Level Security is
  /// what protects the data. Never put the secret/service-role key here.
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: clubSlug != 'mpyc'
        ? ''
        : 'sb_publishable_Bq8PKw4FhQCHWLP4eW13QA_qu-JbzpK',
  );

  /// Which club this build serves by default (clubs.slug).
  static const clubSlug = String.fromEnvironment(
    'CLUB_SLUG',
    defaultValue: 'mpyc',
  );

  static const clubName = String.fromEnvironment(
    'CLUB_NAME',
    defaultValue: clubSlug == 'mpyc' ? 'Monterey Peninsula Yacht Club' : '',
  );
  static const shortName = String.fromEnvironment(
    'CLUB_SHORT_NAME',
    defaultValue: clubSlug == 'mpyc' ? 'MPYC' : '',
  );
  static const siteUrl = String.fromEnvironment(
    'SITE_URL',
    defaultValue: clubSlug == 'mpyc' ? 'https://mpyc-raceday.app' : '',
  );
  // A PKCE link must return to the browser origin that requested it.
  static String get authOrigin =>
      clubSlug == 'mpyc' &&
          Uri.base.scheme == 'https' &&
          Uri.base.host == 'mpyc-raceday-trial.luke-5a1.workers.dev'
      ? Uri.base.origin
      : siteUrl;

  static const backend = String.fromEnvironment(
    'BACKEND',
    defaultValue: 'supabase',
  );
  static bool get useSupabase => backend == 'supabase';
  static bool _isLoopbackHttp(String value) {
    final uri = Uri.tryParse(value);
    return uri?.scheme == 'http' &&
        (uri?.host == '127.0.0.1' || uri?.host == 'localhost');
  }

  // Never substitute fictional readings for a live club, even if a build
  // accidentally includes the local demo flag.
  static bool get localDemo =>
      const bool.fromEnvironment('LOCAL_DECEMBER_DEMO') &&
      !kReleaseMode &&
      _isLoopbackHttp(supabaseUrl) &&
      _isLoopbackHttp(Uri.base.toString());

  static void validate() {
    final localDevelopment =
        !kReleaseMode &&
        _isLoopbackHttp(supabaseUrl) &&
        _isLoopbackHttp(siteUrl);
    if (!useSupabase ||
        clubName.trim().isEmpty ||
        shortName.trim().isEmpty ||
        !RegExp(r'^[a-z0-9-]+$').hasMatch(clubSlug) ||
        !supabasePublishableKey.startsWith('sb_publishable_') ||
        (!localDevelopment &&
            (!RegExp(
                  r'^https://[a-z0-9]+\.supabase\.co$',
                ).hasMatch(supabaseUrl) ||
                Uri.tryParse(siteUrl)?.scheme != 'https')) ||
        (clubSlug != 'mpyc' &&
            (supabaseUrl.contains('gcwmbckpxspesswvxmeh') ||
                siteUrl.contains('mpyc-raceday-trial') ||
                siteUrl == 'https://mpyc-raceday.app'))) {
      throw StateError('Invalid or incomplete RaceDay club configuration');
    }
  }
}
