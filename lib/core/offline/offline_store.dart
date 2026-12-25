import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// A small JSON value kept on the phone, so work done without signal
/// survives the app being closed (finishes, unsent track points).
abstract class OfflineStore {
  Future<Object?> read(String key);
  Future<void> write(String key, Object? value);
}

/// Keeps values in SharedPreferences as JSON strings.
class PrefsOfflineStore implements OfflineStore {
  const PrefsOfflineStore();

  @override
  Future<Object?> read(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String key, Object? value) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = value == null
        ? await prefs.remove(key)
        : await prefs.setString(key, jsonEncode(value));
    if (!saved) throw StateError('Could not save data on this phone');
  }
}

/// Keeps values in memory only (tests).
class MemoryOfflineStore implements OfflineStore {
  final values = <String, Object?>{};

  @override
  Future<Object?> read(String key) async => values[key];

  @override
  Future<void> write(String key, Object? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      // Round-trip through JSON so tests see what the phone would keep.
      values[key] = jsonDecode(jsonEncode(value));
    }
  }
}

final offlineStoreProvider = Provider<OfflineStore>(
  (_) => const PrefsOfflineStore(),
);

/// How long one save may take before it is treated as "no signal".
const offlineSendTimeout = Duration(seconds: 10);

/// True when the server answered and refused the write (permissions,
/// a closed race, bad data), so sending it again will not help.
///
/// Anything else (no network, a timeout, a gateway error, a connection
/// lost mid-request) is worth trying again later.
bool refusedByServer(Object error) {
  if (error is! PostgrestException) return false;
  final code = error.code;
  if (code == null) return false;
  if (code.startsWith('PGRST')) return true;
  // Postgres SQLSTATE codes are five characters; HTTP statuses are three.
  if (code.length != 5) return false;
  const retryable = ['08', '40', '53', '57', '58'];
  return !retryable.any(code.startsWith);
}

final _random = Random.secure();

/// A random version 4 UUID, so a record made without signal has its final
/// id at once and sending it twice never makes a second row.
String newRecordId() {
  final b = List<int>.generate(16, (_) => _random.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String hex(int from, int to) => b
      .sublist(from, to)
      .map((x) => x.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}
