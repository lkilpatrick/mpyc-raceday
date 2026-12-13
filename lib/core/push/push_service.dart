import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'push_config.dart';
import 'push_routing.dart';

/// Background messages with a `notification` block are shown by the OS; the
/// app does nothing extra, but FCM requires a registered top-level handler.
@pragma('vm:entry-point')
Future<void> _onBackgroundMessage(RemoteMessage message) async {}

/// Something the user should see while the app is open.
class ForegroundPush {
  const ForegroundPush({required this.title, required this.body, this.route});
  final String title;
  final String body;
  final String? route;
}

/// Saves a device token for the signed-in user (Supabase RPC
/// `register_push_token`). Abstracted so tests can fake it.
typedef TokenSaver =
    Future<void> Function({
      required String token,
      required String platform,
      required String? clubId,
    });

Future<void> _saveWithSupabase({
  required String token,
  required String platform,
  required String? clubId,
}) => Supabase.instance.client.rpc(
  'register_push_token',
  params: {
    'p_token': token,
    'p_platform': platform,
    'p_club': clubId,
    'p_app_version': const String.fromEnvironment('APP_VERSION'),
  },
);

/// Firebase Cloud Messaging on iOS and Android. Remote push is sent by the
/// club's Cloudflare Worker (cloudflare/src/push.js); this class only gets
/// permission, keeps the device token registered and routes taps.
class PushService {
  PushService({
    TokenSaver? saveToken,
    TargetPlatform? platform,
    FirebaseOptions? options,
  }) : _saveToken = saveToken ?? _saveWithSupabase,
       _platform = platform ?? defaultTargetPlatform,
       _options =
           options ?? PushConfig.optionsFor(platform ?? defaultTargetPlatform);

  final TokenSaver _saveToken;
  final TargetPlatform _platform;
  final FirebaseOptions? _options;

  final _taps = StreamController<String>.broadcast();
  final _foreground = StreamController<ForegroundPush>.broadcast();
  final _subs = <StreamSubscription<dynamic>>[];
  Future<bool>? _ready;
  String? _registeredFor;

  /// In-app routes from tapped notifications (already validated).
  Stream<String> get taps => _taps.stream;

  /// Messages that arrive while the app is in the foreground.
  Stream<ForegroundPush> get foreground => _foreground.stream;

  bool get isConfigured => _options != null && !kIsWeb;

  Future<bool> _init() async {
    if (!isConfigured) return false;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: _options);
      }
      FirebaseMessaging.onBackgroundMessage(_onBackgroundMessage);
      await _createAndroidChannels();
      final messaging = FirebaseMessaging.instance;
      // Foreground messages are shown in-app (see [foreground]), not as a
      // second system banner.
      await messaging.setForegroundNotificationPresentationOptions(
        alert: false,
        badge: true,
        sound: false,
      );
      _subs.add(FirebaseMessaging.onMessage.listen(_onForegroundMessage));
      _subs.add(FirebaseMessaging.onMessageOpenedApp.listen(_onTap));
      final initial = await messaging.getInitialMessage();
      if (initial != null) _onTap(initial);
      return true;
    } catch (e) {
      debugPrint('Push disabled: $e');
      return false;
    }
  }

  Future<bool> ensureReady() => _ready ??= _init();

  /// Ask for permission and register this device for [userId] in [clubId].
  /// Safe to call repeatedly; it only does work when the user or club changes.
  Future<void> register({required String userId, String? clubId}) async {
    final key = '$userId/$clubId';
    if (_registeredFor == key || !await ensureReady()) return;
    _registeredFor = key;
    final platform = PushConfig.platformName(_platform);
    if (platform == null) return;
    try {
      final messaging = FirebaseMessaging.instance;
      final settings = await messaging.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      if (_platform == TargetPlatform.iOS) {
        // FCM can't mint a token until APNs has handed one to the app.
        for (var i = 0; i < 10 && await messaging.getAPNSToken() == null; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 500));
        }
      }
      // Registration tokens still work while FCM migrates to Firebase
      // Installation IDs (register()/onRegistered). Move with the Worker
      // once FID sends are verified; see docs/PUSH_SETUP.md.
      // ignore: deprecated_member_use
      final token = await messaging.getToken();
      if (token != null) {
        await _saveToken(token: token, platform: platform, clubId: clubId);
      }
      _subs.add(
        // ignore: deprecated_member_use
        messaging.onTokenRefresh.listen(
          (t) => _saveToken(
            token: t,
            platform: platform,
            clubId: clubId,
          ).catchError((Object e) => debugPrint('Push token save: $e')),
        ),
      );
    } catch (e) {
      _registeredFor = null;
      debugPrint('Push registration failed: $e');
    }
  }

  /// On sign-out: drop this device's token so the next user gets a fresh one
  /// and the old one is pruned by the Worker (FCM reports it unregistered).
  Future<void> unregister() async {
    if (_registeredFor == null || !isConfigured) return;
    _registeredFor = null;
    try {
      // ignore: deprecated_member_use
      await FirebaseMessaging.instance.deleteToken();
    } catch (e) {
      debugPrint('Push token delete: $e');
    }
  }

  void _onForegroundMessage(RemoteMessage m) {
    final n = m.notification;
    if (n == null) return;
    _foreground.add(
      ForegroundPush(
        title: n.title ?? '',
        body: n.body ?? '',
        route: safePushRoute(m.data['route']),
      ),
    );
  }

  void _onTap(RemoteMessage m) {
    final route = safePushRoute(m.data['route']);
    if (route != null) _taps.add(route);
  }

  Future<void> _createAndroidChannels() async {
    if (_platform != TargetPlatform.android) return;
    final android = FlutterLocalNotificationsPlugin()
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    // Channel ids must match cloudflare/src/push.js buildMessage().
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        'raceday_urgent',
        'Race committee and weather',
        description: 'Postponements, course changes and weather alerts',
        importance: Importance.high,
      ),
    );
    await android?.createNotificationChannel(
      const AndroidNotificationChannel(
        'raceday_general',
        'Club updates',
        description: 'Duty reminders, crew changes, incidents and maintenance',
      ),
    );
  }

  Future<void> dispose() async {
    for (final s in _subs) {
      await s.cancel();
    }
    await _taps.close();
    await _foreground.close();
  }
}
