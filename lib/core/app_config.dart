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
}
