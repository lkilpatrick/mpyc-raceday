/// Build-time configuration, supplied with `--dart-define` or
/// `--dart-define-from-file=.env`.
///
/// Every value here is compiled into the client and is visible to anyone who
/// has the app or the web bundle. Never add server secrets (such as the
/// Clubspot API key) here; those belong in Cloud Functions configuration.
abstract final class AppConfig {
  /// OpenWeather API key for supplementary weather data. Empty disables it.
  static const openWeatherApiKey = String.fromEnvironment(
    'OPENWEATHER_API_KEY',
  );

  /// URL of the manual member sync endpoint.
  static const manualSyncUrl = String.fromEnvironment(
    'MANUAL_SYNC_URL',
    defaultValue: clubSlug != 'mpyc'
        ? ''
        : 'https://manualmembersync-kxa7ukqkaq-uc.a.run.app',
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
  static void validate() {
    if (!useSupabase && backend == 'firebase' && clubSlug == 'mpyc') return;
    if (!useSupabase ||
        clubName.trim().isEmpty ||
        shortName.trim().isEmpty ||
        !RegExp(r'^[a-z0-9-]+$').hasMatch(clubSlug) ||
        !supabasePublishableKey.startsWith('sb_publishable_') ||
        !RegExp(r'^https://[a-z0-9]+\.supabase\.co$').hasMatch(supabaseUrl) ||
        Uri.tryParse(siteUrl)?.scheme != 'https' ||
        (clubSlug != 'mpyc' &&
            (supabaseUrl.contains('gcwmbckpxspesswvxmeh') ||
                siteUrl.contains('mpyc-raceday-trial') ||
                siteUrl == 'https://mpyc-raceday.app'))) {
      throw StateError('Invalid or incomplete RaceDay club configuration');
    }
  }
}
