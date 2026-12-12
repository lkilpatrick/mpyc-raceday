import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The current time. Override in tests to control time.
typedef Clock = DateTime Function();

final clockProvider = Provider<Clock>((ref) => DateTime.now);
