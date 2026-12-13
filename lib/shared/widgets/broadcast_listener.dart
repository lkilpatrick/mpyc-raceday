import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:raceday_domain/data.dart' as d;

import '../../core/backend_providers.dart';
import '../../features/app_mode/data/app_mode.dart';
import '../../features/courses/data/models/fleet_broadcast.dart';

/// Wraps the app to listen for fleet broadcasts and show popup modals.
///
/// Filters broadcasts by [BroadcastTarget] based on the current app mode:
/// - everyone → all modes
/// - skippersOnly → skipper mode only
/// - onshore → onshore + crew modes
class BroadcastListener extends ConsumerStatefulWidget {
  const BroadcastListener({super.key, this.navigatorKey, required this.child});

  /// The app navigator. This widget wraps the router's Navigator, so its own
  /// context cannot show dialogs; they go through this key instead.
  final GlobalKey<NavigatorState>? navigatorKey;
  final Widget child;

  @override
  ConsumerState<BroadcastListener> createState() => _BroadcastListenerState();
}

class _BroadcastListenerState extends ConsumerState<BroadcastListener> {
  StreamSubscription<List<d.FleetBroadcast>>? _sub;
  ProviderSubscription<AsyncValue<d.Club?>>? _clubSub;
  final Set<String> _shownIds = {};
  bool _dialogOpen = false;
  String? _clubId;

  @override
  void initState() {
    super.initState();
    _clubSub = ref.listenManual(currentClubProvider, (_, next) {
      final id = next.value?.id;
      if (id != _clubId) _startListening(id);
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _clubSub?.close();
    super.dispose();
  }

  void _startListening(String? clubId) {
    _sub?.cancel();
    _sub = null;
    _clubId = clubId;
    if (clubId == null) return;
    // Only pop up broadcasts sent from now on (avoid replaying old ones).
    final cutoff = DateTime.now().subtract(const Duration(seconds: 30));
    _sub = ref
        .read(broadcastRepositoryProvider)
        .watchBroadcasts(clubId, limit: 5)
        .listen((list) => _onBroadcasts(list, cutoff), onError: (_) {});
  }

  void _onBroadcasts(List<d.FleetBroadcast> list, DateTime cutoff) {
    final mode = currentAppMode();

    for (final b in list) {
      final sentAt = b.sentAt;
      if (sentAt == null || !sentAt.isAfter(cutoff)) continue;
      if (_shownIds.contains(b.id)) continue;
      _shownIds.add(b.id);

      final target = switch (b.target) {
        d.BroadcastTarget.everyone => BroadcastTarget.everyone,
        d.BroadcastTarget.skippersOnly => BroadcastTarget.skippersOnly,
        d.BroadcastTarget.onshore => BroadcastTarget.onshore,
      };

      // Filter by target
      if (!_shouldShow(target, mode)) continue;

      _showBroadcastModal(
        broadcastId: b.id,
        message: b.message,
        typeStr: _camel(b.type),
        requiresAck: b.requiresAck,
      );
    }
  }

  /// Broadcast types are stored snake_case ('general_recall').
  static String _camel(String s) =>
      s.replaceAllMapped(RegExp('_([a-z])'), (m) => m.group(1)!.toUpperCase());

  bool _shouldShow(BroadcastTarget target, AppMode mode) {
    return switch (target) {
      BroadcastTarget.everyone => true,
      BroadcastTarget.skippersOnly => mode == AppMode.skipper,
      BroadcastTarget.onshore =>
        mode == AppMode.onshore || mode == AppMode.crew,
    };
  }

  Future<void> _showBroadcastModal({
    required String broadcastId,
    required String message,
    required String typeStr,
    required bool requiresAck,
  }) async {
    if (_dialogOpen || !mounted) return;
    final dialogHost = widget.navigatorKey?.currentContext ?? context;
    if (Navigator.maybeOf(dialogHost) == null) return;
    _dialogOpen = true;

    final typeLabel = _friendlyType(typeStr);
    final color = _typeColor(typeStr);

    await showDialog<void>(
      context: dialogHost,
      barrierDismissible: !requiresAck,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(Icons.campaign, color: color, size: 36),
        title: Text(
          typeLabel,
          style: TextStyle(fontWeight: FontWeight.bold, color: color),
        ),
        content: Text(message, style: const TextStyle(fontSize: 16)),
        actions: [
          if (requiresAck)
            FilledButton(
              onPressed: () {
                _acknowledge(broadcastId);
                Navigator.pop(dialogContext);
              },
              child: const Text('ACKNOWLEDGE'),
            )
          else
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('OK'),
            ),
        ],
      ),
    );

    _dialogOpen = false;
  }

  Future<void> _acknowledge(String broadcastId) async {
    final clubId = _clubId;
    if (clubId == null) return;
    try {
      await ref
          .read(broadcastRepositoryProvider)
          .acknowledge(clubId, broadcastId);
    } catch (_) {}
  }

  static String _friendlyType(String type) {
    return switch (type) {
      'courseSelection' => 'Course Selection',
      'postponement' => 'Race Postponed',
      'abandonment' => 'Race Abandoned',
      'courseChange' => 'Course Change',
      'generalRecall' => 'General Recall',
      'shortenedCourse' => 'Shortened Course',
      'shortenCourse' => 'Shortened Course',
      'cancellation' => 'Race Cancelled',
      'vhfChannelChange' => 'VHF Channel Change',
      'abandonTooMuchWind' => 'Abandoned — Too Much Wind',
      'abandonTooLittleWind' => 'Abandoned — Too Little Wind',
      _ => 'Fleet Broadcast',
    };
  }

  static Color _typeColor(String type) {
    return switch (type) {
      'postponement' => Colors.orange,
      'abandonment' || 'abandonTooMuchWind' || 'cancellation' => Colors.red,
      'abandonTooLittleWind' => Colors.amber.shade800,
      'generalRecall' => Colors.purple,
      'shortenedCourse' || 'shortenCourse' => Colors.teal,
      'vhfChannelChange' => Colors.indigo,
      'courseSelection' || 'courseChange' => Colors.blue,
      _ => Colors.grey.shade700,
    };
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
