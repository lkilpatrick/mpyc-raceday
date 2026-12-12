import 'dart:async';

import 'package:flutter/foundation.dart';

/// Notifies listeners whenever [stream] emits, so a GoRouter re-runs its
/// redirect (for example on sign-in or sign-out).
class StreamRefreshListenable extends ChangeNotifier {
  StreamRefreshListenable(Stream<Object?> stream) {
    _sub = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<Object?> _sub;

  @override
  void dispose() {
    unawaited(_sub.cancel());
    super.dispose();
  }
}
