import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';

/// Subtle banner shown at top of screen when device is offline.
class NetworkStatusBanner extends StatefulWidget {
  const NetworkStatusBanner({super.key, required this.child});

  final Widget child;

  @override
  State<NetworkStatusBanner> createState() => _NetworkStatusBannerState();
}

class _NetworkStatusBannerState extends State<NetworkStatusBanner> {
  bool _isOffline = false;
  StreamSubscription<List<ConnectivityResult>>? _sub;

  @override
  void initState() {
    super.initState();
    _sub = Connectivity().onConnectivityChanged.listen((results) {
      final offline = results.every((r) => r == ConnectivityResult.none);
      if (mounted && offline != _isOffline) {
        setState(() => _isOffline = offline);
      }
    });
    _checkInitial();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _checkInitial() async {
    final results = await Connectivity().checkConnectivity();
    if (mounted) {
      setState(() =>
          _isOffline = results.every((r) => r == ConnectivityResult.none));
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
