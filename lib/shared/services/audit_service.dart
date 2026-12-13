import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:raceday_backend_supabase/raceday_backend_supabase.dart';
import 'package:raceday_domain/data.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthUser;

import '../../core/app_config.dart';

/// Centralized audit logging. Writes significant create / update / delete
/// actions to the club's `audit_log` table through [AuditRepository].
///
/// Callers construct it without a ref (`AuditService().log(...)`), so it
/// resolves the Supabase client and the current club itself.
class AuditService {
  AuditService({
    SupabaseClient? client,
    AuditRepository? repository,
    String? clubId,
    String? defaultUserId,
    String? defaultUserName,
  }) : _client = client,
       _repository = repository,
       _overrideClubId = clubId,
       _defaultUserId = defaultUserId,
       _defaultUserName = defaultUserName;

  final SupabaseClient? _client;
  final AuditRepository? _repository;
  final String? _overrideClubId;
  final String? _defaultUserId;
  final String? _defaultUserName;
  static String? _clubId;

  /// Log an action. [category] is used for filtering in the UI
  /// (e.g. 'checklist', 'incident', 'course', 'member', 'maintenance',
  /// 'settings', 'sync', 'checkin', 'crew', 'timing').
  /// [source] indicates origin: 'web', 'mobile', or 'system'.
  Future<void> log({
    required String action,
    required String entityType,
    required String entityId,
    required String category,
    Map<String, dynamic> details = const {},
    String? userId,
    String source = 'web',
  }) async {
    try {
      final repo = _repository;
      if (repo != null) {
        final clubId = _overrideClubId;
        if (clubId == null) return;
        await repo.log(
          AuditEntry(
            clubId: clubId,
            action: action,
            userId: userId ?? _defaultUserId,
            userName: _defaultUserName ?? userId ?? _defaultUserId ?? '',
            category: category,
            entityType: entityType,
            entityId: entityId,
            details: details,
            source: source,
          ),
        );
        return;
      }

      final client = _client ?? Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return;
      final clubId =
          _overrideClubId ??
          (_clubId ??= (await SupabaseClubRepository(
            client,
          ).getClubBySlug(AppConfig.clubSlug))?.id);
      if (clubId == null) return;
      final name =
          user.userMetadata?['display_name'] as String? ??
          user.userMetadata?['full_name'] as String? ??
          user.email ??
          user.id;
      await SupabaseAuditRepository(client).log(
        AuditEntry(
          clubId: clubId,
          action: action,
          userId: userId ?? user.id,
          userName: name,
          category: category,
          entityType: entityType,
          entityId: entityId,
          details: details,
          source: source,
        ),
      );
    } catch (_) {
      // Audit logging is best-effort — never block the main operation
    }
  }
}

/// Global provider for the audit service.
final auditServiceProvider = Provider<AuditService>((ref) => AuditService());
