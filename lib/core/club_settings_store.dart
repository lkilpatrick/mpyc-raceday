import 'package:raceday_backend_supabase/raceday_backend_supabase.dart';
import 'package:raceday_domain/data.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import 'app_config.dart';

/// Club settings and integration config for widgets without a ref:
/// `club_settings` rows by key, `club_integrations` config, and secrets
/// that go straight to Vault (never read back).
class ClubSettingsStore {
  ClubSettingsStore({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  static String? _clubId;

  ClubRepository get _clubs => SupabaseClubRepository(_client);

  Future<String> _club() async {
    final id =
        _clubId ??= (await _clubs.getClubBySlug(AppConfig.clubSlug))?.id;
    if (id == null) throw StateError('Club ${AppConfig.clubSlug} not found');
    return id;
  }

  Future<Map<String, Object?>> get(String key) async =>
      await _clubs.getSetting(await _club(), key) ?? const {};

  Future<void> set(String key, Map<String, Object?> value) async =>
      _clubs.setSetting(await _club(), key, value);

  Future<Map<String, Object?>> integration(String provider) async =>
      await _clubs.getIntegrationConfig(await _club(), provider) ?? const {};

  Future<void> setIntegration(
    String provider,
    Map<String, Object?> config,
  ) async => _clubs.setIntegrationConfig(await _club(), provider, config);

  Future<void> setSecret(String provider, String secret) async =>
      _clubs.setIntegrationSecret(await _club(), provider, secret);

  Stream<List<AuditEntry>> watchAudit({int limit = 200}) async* {
    yield* SupabaseAuditRepository(
      _client,
    ).watchLog(await _club(), limit: limit);
  }
}
