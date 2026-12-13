import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The current time. Override in tests to control time.
typedef Clock = DateTime Function();

final clockProvider = Provider<Clock>((ref) => DateTime.now);

/// Rebuilds a provider at the next local midnight. Repositories capture
/// "today" when their stream is created, so a provider that lists today's
/// events must start over when the date changes or it keeps showing
/// yesterday (or nothing) to an app left open overnight.
void refreshAtMidnight(Ref ref, {DateTime Function() now = DateTime.now}) {
  final t = now();
  final tomorrow = DateTime(t.year, t.month, t.day + 1);
  final timer = Timer(tomorrow.difference(t), ref.invalidateSelf);
  ref.onDispose(timer.cancel);
}
