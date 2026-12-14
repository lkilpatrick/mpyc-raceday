import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

/// Subtle banner shown at top of screen when device is offline.
///
/// The connectivity stream only reports changes, so a stale "offline" from
/// the first check (seen after a hot restart, or when the radio wakes up
/// slowly) would stick forever. While offline the banner re-checks every
/// [recheckInterval] and on app resume, and a late initial check never
/// overrides a newer stream event.
class NetworkStatusBanner extends StatefulWidget {
  const NetworkStatusBanner({
    super.key,
    required this.child,
    this.checkConnectivity,
    this.connectivityChanges,
    this.recheckInterval = const Duration(seconds: 10),
  });

  final Widget child;

  /// Test seams; default to connectivity_plus.
  final Future<List<ConnectivityResult>> Function()? checkConnectivity;
  final Stream<List<ConnectivityResult>>? connectivityChanges;
  final Duration recheckInterval;

  @override
  State<NetworkStatusBanner> createState() => _NetworkStatusBannerState();
}

class _NetworkStatusBannerState extends State<NetworkStatusBanner>
    with WidgetsBindingObserver {
  bool _isOffline = false;
  StreamSubscription<List<ConnectivityResult>>? _sub;
  Timer? _recheck;
  int _generation = 0;

  static bool _offline(List<ConnectivityResult> r) =>
      r.every((x) => x == ConnectivityResult.none);

  Future<List<ConnectivityResult>> _check() =>
      (widget.checkConnectivity ?? Connectivity().checkConnectivity)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _sub = (widget.connectivityChanges ??
            Connectivity().onConnectivityChanged)
        .listen((results) {
      _generation++;
      _apply(_offline(results));
    });
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _recheck?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final gen = _generation;
    try {
      final results = await _check();
      // A stream event that arrived meanwhile is newer than this answer.
      if (gen != _generation) return;
      _apply(_offline(results));
    } catch (_) {
      // Leave the current state; the next event or recheck will correct it.
    }
  }

  void _apply(bool offline) {
    if (!mounted) return;
    if (offline != _isOffline) setState(() => _isOffline = offline);
    if (offline) {
      _recheck ??= Timer.periodic(widget.recheckInterval, (_) => _refresh());
    } else {
      _recheck?.cancel();
      _recheck = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    // This sits above the app's Navigator: there is no Material or
    // DefaultTextStyle here, and the banner must clear the status bar itself.
    final topInset = MediaQuery.paddingOf(context).top;
    return Column(
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 300),
          child: _isOffline
              ? Material(
                  color: Colors.grey.shade800,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(8, topInset + 4, 8, 6),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.cloud_off, size: 14, color: Colors.white70),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'You are offline — changes will sync when reconnected',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
        Expanded(
          // The banner already covers the status bar, so the page below
          // must not pad for it again.
          child: _isOffline
              ? MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: widget.child,
                )
              : widget.child,
        ),
      ],
    );
  }
}
