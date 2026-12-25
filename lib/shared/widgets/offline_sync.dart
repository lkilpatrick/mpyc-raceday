import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/backend_providers.dart';
import '../../core/race_day_providers.dart';
import '../../features/race_mode/application/pending_tracks.dart';
import '../../features/timing/application/finish_outbox.dart';

/// Sends work kept on the phone while there was no signal: finishes taken
/// by the race committee and boat track points.
///
/// Tries when the app starts, when it comes back to the foreground, when
/// the connection changes and every [retryEvery] while anything waits.
class OfflineSync extends ConsumerStatefulWidget {
  const OfflineSync({
    super.key,
    required this.child,
    this.connectivityChanges,
    this.retryEvery = const Duration(seconds: 30),
  });

  final Widget child;

  /// Test seam; defaults to connectivity_plus.
  final Stream<List<ConnectivityResult>>? connectivityChanges;
  final Duration retryEvery;

  @override
  ConsumerState<OfflineSync> createState() => _OfflineSyncState();
}

class _OfflineSyncState extends ConsumerState<OfflineSync>
    with WidgetsBindingObserver {
  StreamSubscription<List<ConnectivityResult>>? _sub;
  Timer? _timer;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    try {
      _sub =
          (widget.connectivityChanges ?? Connectivity().onConnectivityChanged)
              .listen((r) {
                if (r.any((x) => x != ConnectivityResult.none)) _sync();
              }, onError: (_) {});
    } catch (_) {
      // No connectivity plugin (tests): the timer still retries.
    }
    _timer = Timer.periodic(widget.retryEvery, (_) => _sync());
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _sync();
  }

  Future<void> _sync() async {
    if (_running || !mounted) return;
    // Nothing can be sent until someone is signed in to a club.
    if (ref.read(currentClubIdProvider) == null ||
        ref.read(currentUidProvider) == null) {
      return;
    }
    _running = true;
    try {
      try {
        await ref.read(finishOutboxProvider.notifier).flush();
      } catch (_) {}
      if (!mounted) return;
      try {
        await resendPendingTracks(
          ref.read(trackingRepositoryProvider),
          ref.read(pendingTrackStoreProvider),
          canUpload: (track) =>
              mounted &&
              track.belongsTo(
                ref.read(currentClubIdProvider),
                ref.read(currentUidProvider),
              ),
        );
      } catch (_) {}
    } finally {
      _running = false;
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
