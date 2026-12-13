import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/push/push_config.dart';
import 'package:mpyc_raceday/core/push/push_routing.dart';
import 'package:mpyc_raceday/core/push/push_service.dart';

void main() {
  group('safePushRoute', () {
    test('accepts app routes the Worker sends', () {
      for (final r in [
        '/home',
        '/crew-home',
        '/weather',
        '/skipper-race/3f2a9c1e-5b7d-4e8a-9c21-7d4e5f6a8b90',
        '/courses/display/abc',
        '/incidents/detail/abc-123',
        '/maintenance/detail/x',
        '/schedule/event/e1',
      ]) {
        expect(safePushRoute(r), r, reason: r);
      }
    });

    test('rejects URLs, unknown screens and odd input', () {
      for (final r in <Object?>[
        null,
        42,
        '',
        'home',
        'https://evil.example/home',
        '//evil.example/home',
        '/admin',
        '/login',
        '/home/../admin',
        '/incidents/detail/a b',
        '/home?x=1',
        '/${'a' * 300}',
      ]) {
        expect(safePushRoute(r), isNull, reason: '$r');
      }
    });
  });

  group('PushConfig.optionsFor', () {
    test('MPYC builds default to the mpyc-raceday Firebase project', () {
      final android = PushConfig.optionsFor(
        TargetPlatform.android,
        isWeb: false,
      )!;
      expect(android.projectId, 'mpyc-raceday');
      expect(android.appId, '1:856196031997:android:34c6622025196fd2dee594');
      final ios = PushConfig.optionsFor(TargetPlatform.iOS, isWeb: false)!;
      expect(ios.iosBundleId, 'org.sailsc.raceday');
    });

    test('is off without settings, on web and on desktop', () {
      expect(
        PushConfig.optionsFor(
          TargetPlatform.android,
          isWeb: false,
          projectId: '',
          senderId: '',
        ),
        isNull,
      );
      expect(
        PushConfig.optionsFor(
          TargetPlatform.android,
          isWeb: true,
          projectId: 'p',
          senderId: '1',
          androidAppId: 'a',
          androidApiKey: 'k',
        ),
        isNull,
      );
      expect(
        PushConfig.optionsFor(
          TargetPlatform.macOS,
          isWeb: false,
          projectId: 'p',
          senderId: '1',
        ),
        isNull,
      );
    });

    test('builds per-platform options', () {
      final android = PushConfig.optionsFor(
        TargetPlatform.android,
        isWeb: false,
        projectId: 'raceday-push',
        senderId: '123',
        androidAppId: '1:123:android:abc',
        androidApiKey: 'AIza-android',
      )!;
      expect(android.appId, '1:123:android:abc');
      expect(android.messagingSenderId, '123');
      final ios = PushConfig.optionsFor(
        TargetPlatform.iOS,
        isWeb: false,
        projectId: 'raceday-push',
        senderId: '123',
        iosAppId: '1:123:ios:def',
        iosApiKey: 'AIza-ios',
        iosBundleId: 'org.example.club',
      )!;
      expect(ios.iosBundleId, 'org.example.club');
      expect(
        PushConfig.optionsFor(
          TargetPlatform.iOS,
          isWeb: false,
          projectId: 'raceday-push',
          senderId: '123',
          iosAppId: '',
        ),
        isNull,
      );
    });
  });

  test(
    'an unconfigured PushService never touches Firebase or saves tokens',
    () async {
      var saves = 0;
      final push = PushService(
        platform: TargetPlatform.linux,
        saveToken:
            ({required token, required platform, required clubId}) async =>
                saves++,
      );
      expect(push.isConfigured, isFalse);
      expect(await push.ensureReady(), isFalse);
      await push.register(userId: 'u1', clubId: 'c1');
      await push.unregister();
      expect(saves, 0);
      await push.dispose();
    },
  );
}
