import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/push/push_service.dart';
import '../../core/race_day_providers.dart';

final pushServiceProvider = Provider<PushService>((ref) {
  final service = PushService();
  ref.onDispose(service.dispose);
  return service;
});

/// Keeps this device registered for remote push while a member is signed in,
/// opens the right screen when a notification is tapped, and shows messages
/// that arrive while the app is open as a snack bar.
class PushListener extends ConsumerStatefulWidget {
  const PushListener({super.key, required this.router, required this.child});

  final GoRouter router;
  final Widget child;

  @override
  ConsumerState<PushListener> createState() => _PushListenerState();
}

class _PushListenerState extends ConsumerState<PushListener> {
  final _subs = <StreamSubscription<dynamic>>[];
  String? _uid;

  @override
  void initState() {
    super.initState();
    final push = ref.read(pushServiceProvider);
    if (!push.isConfigured) return;
    _subs
      ..add(push.taps.listen(widget.router.go))
      ..add(push.foreground.listen(_showForeground));
    ref.listenManual<(String?, String?)>(
      _identity,
      (_, next) => _sync(push, next.$1, next.$2),
      fireImmediately: true,
    );
  }

  static final _identity = Provider<(String?, String?)>(
    (ref) => (ref.watch(currentUidProvider), ref.watch(currentClubIdProvider)),
  );

  void _sync(PushService push, String? uid, String? clubId) {
    if (uid == null) {
      if (_uid != null) unawaited(push.unregister());
    } else if (clubId != null) {
      unawaited(push.register(userId: uid, clubId: clubId));
    }
    _uid = uid;
  }

  void _showForeground(ForegroundPush p) {
    final context = widget.router.routerDelegate.navigatorKey.currentContext;
    final messenger = context == null
        ? null
        : ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(p.body.isEmpty ? p.title : '${p.title}: ${p.body}'),
        duration: const Duration(seconds: 6),
        action: p.route == null
            ? null
            : SnackBarAction(
                label: 'Open',
                onPressed: () => widget.router.go(p.route!),
              ),
      ),
    );
  }

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
