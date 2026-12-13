import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// Daily on-water / off-water safety check-in record for a Skipper, Crew, or RC member.
@immutable
class WaterCheckin {
  const WaterCheckin({
    required this.id,
    required this.clubId,
    required this.userId,
    required this.memberName,
    required this.role,
    required this.sessionDate,
    required this.status,
    required this.checkedInAt,
    this.eventId,
    this.boatName = '',
    this.sailNumber = '',
    this.checkedOutAt,
  });

  final String id;
  final String clubId;
  final String? eventId;
  final String userId;
  final String memberName;
  final String boatName;
  final String sailNumber;

  /// `'skipper'`, `'crew'`, or `'rc'`.
  final String role;
  final String sessionDate;

  /// `'on_water'` or `'off_water'`.
  final String status;
  final DateTime checkedInAt;
  final DateTime? checkedOutAt;

  bool get isOnWater => status == 'on_water';

  String get roleLabel => switch (role) {
    'skipper' => 'Skipper',
    'crew' => 'Crew',
    'rc' => 'RC',
    _ => role,
  };

  factory WaterCheckin.fromRow(Map<String, dynamic> r) => WaterCheckin(
    id: r['id'] as String? ?? '',
    clubId: r['club_id'] as String? ?? '',
    eventId: r['event_id'] as String?,
    userId: r['user_id'] as String? ?? '',
    memberName: r['member_name'] as String? ?? '',
    boatName: r['boat_name'] as String? ?? '',
    sailNumber: r['sail_number'] as String? ?? '',
    role: r['role'] as String? ?? 'crew',
    sessionDate: r['session_date'] as String? ?? '',
    status: r['status'] as String? ?? 'on_water',
    checkedInAt:
        DateTime.tryParse(r['checked_in_at'] as String? ?? '') ??
        DateTime.now(),
    checkedOutAt: DateTime.tryParse(r['checked_out_at'] as String? ?? ''),
  );
}

/// Manages daily on-water safety check-ins and the 30-minute check-in reminder.
class WaterCheckinService {
  WaterCheckinService(this._db);

  final SupabaseClient _db;

  static const Duration defaultAlertDelay = Duration(minutes: 30);
  static const int _alertNotificationId = 42030;

  static final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();
  static bool _notificationsInitialized = false;
  static Timer? _foregroundTimer;

  static String todayDateString([DateTime? now]) {
    final d = now ?? DateTime.now();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  /// Compute when the 30-minute check-in alert should fire, anchored to the
  /// first check-in of the day (or [fallbackAnchor] if that window already passed).
  static DateTime computeAlertTime({
    required DateTime firstCheckinAt,
    required DateTime now,
    Duration delay = defaultAlertDelay,
  }) {
    final fromFirst = firstCheckinAt.add(delay);
    if (fromFirst.isAfter(now)) return fromFirst;
    return now.add(delay);
  }

  Stream<List<WaterCheckin>> watchTodaysCheckins(String clubId) {
    final today = todayDateString();
    return _db
        .from('water_checkins')
        .stream(primaryKey: ['id'])
        .eq('club_id', clubId)
        .order('checked_in_at', ascending: true)
        .map(
          (rows) => rows
              .where((r) => r['session_date'] == today)
              .map(WaterCheckin.fromRow)
              .toList(),
        );
  }

  /// Mark the signed-in user as ON the water for today and schedule the
  /// 30-minute check-in reminder.
  Future<WaterCheckin> checkInOnWater({
    required String clubId,
    required String userId,
    required String memberName,
    required String role,
    String? eventId,
    String boatName = '',
    String sailNumber = '',
    DateTime? firstCheckinToday,
    VoidCallback? onForegroundAlert,
  }) async {
    final now = DateTime.now().toUtc();
    final today = todayDateString();
    final row = await _db
        .from('water_checkins')
        .upsert(
          {
            'club_id': clubId,
            'event_id': ?eventId,
            'user_id': userId,
            'member_name': memberName,
            'boat_name': boatName,
            'sail_number': sailNumber,
            'role': role,
            'session_date': today,
            'status': 'on_water',
            'checked_in_at': now.toIso8601String(),
            'checked_out_at': null,
          },
          onConflict: 'club_id,user_id,session_date',
        )
        .select()
        .single();

    final checkin = WaterCheckin.fromRow(row);
    final anchor = firstCheckinToday ?? checkin.checkedInAt;
    final alertAt = computeAlertTime(
      firstCheckinAt: anchor,
      now: DateTime.now(),
    );
    await scheduleCheckinAlert(alertAt, onForegroundAlert: onForegroundAlert);
    return checkin;
  }

  /// Mark a user as OFF the water (safely ashore) and cancel any pending alert
  /// if checking out yourself.
  Future<void> checkOutOffWater({
    required String checkinId,
    required bool isSelf,
  }) async {
    await _db
        .from('water_checkins')
        .update({
          'status': 'off_water',
          'checked_out_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', checkinId);
    if (isSelf) {
      await cancelCheckinAlert();
    }
  }

  static Future<void> _ensureNotificationsInit() async {
    if (_notificationsInitialized || kIsWeb) return;
    try {
      tz.initializeTimeZones();
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwin = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      await _notifications.initialize(
        settings: const InitializationSettings(
          android: android,
          iOS: darwin,
        ),
      );
      _notificationsInitialized = true;
    } catch (_) {
      // Non-fatal in tests or unsupported platforms.
    }
  }

  /// Schedule a 30-minute safety check-in reminder notification (plus a
  /// foreground timer so open apps show an alert immediately).
  static Future<void> scheduleCheckinAlert(
    DateTime alertAt, {
    VoidCallback? onForegroundAlert,
  }) async {
    _foregroundTimer?.cancel();
    final remaining = alertAt.difference(DateTime.now());
    if (remaining > Duration.zero && onForegroundAlert != null) {
      _foregroundTimer = Timer(remaining, onForegroundAlert);
    }

    if (kIsWeb) return;
    try {
      await _ensureNotificationsInit();
      final scheduled = tz.TZDateTime.from(alertAt.toUtc(), tz.UTC);
      await _notifications.zonedSchedule(
        id: _alertNotificationId,
        title: 'On-Water Safety Check-In',
        body:
            '30 minutes since first check-in — remember to check out when back ashore.',
        scheduledDate: scheduled,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'water_checkin_alerts',
            'On-Water Safety Check-Ins',
            channelDescription:
                'Reminders to confirm on-water and back-ashore safety check-ins',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(
            presentAlert: true,
            presentSound: true,
          ),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      );
    } catch (_) {
      // Non-fatal in test environments or when permissions are denied.
    }
  }

  static Future<void> cancelCheckinAlert() async {
    _foregroundTimer?.cancel();
    _foregroundTimer = null;
    if (kIsWeb) return;
    try {
      if (_notificationsInitialized) {
        await _notifications.cancel(id: _alertNotificationId);
      }
    } catch (_) {
      // Non-fatal.
    }
  }
}
