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
    defaultValue: 'https://manualmembersync-kxa7ukqkaq-uc.a.run.app',
  );

  /// Supabase project URL. The default is the MPYC project; another club's
  /// build points this at its own project.
  static const supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://gcwmbckpxspesswvxmeh.supabase.co',
  );

  /// Supabase publishable (client) key. Safe to ship: Row Level Security is
  /// what protects the data. Never put the secret/service-role key here.
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: 'sb_publishable_Bq8PKw4FhQCHWLP4eW13QA_qu-JbzpK',
  );

  /// Which club this build serves by default (clubs.slug).
  static const clubSlug = String.fromEnvironment(
    'CLUB_SLUG',
    defaultValue: 'mpyc',
  );

  /// Which backend the screens use while they move over (Phase 3):
  /// 'firebase' (default) or 'supabase'. Features switch one by one behind
  /// this flag; once all have, Supabase becomes the default.
  static const backend = String.fromEnvironment(
    'BACKEND',
    defaultValue: 'firebase',
  );

  static bool get useSupabase => backend == 'supabase';
}
