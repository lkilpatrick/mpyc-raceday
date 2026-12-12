import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/mode_access.dart';

/// Hides race viewer screens from members who may not use the viewer
/// right now (skippers and crew while a race is running, RRS 41). It
/// rebuilds when a race starts, so a page left open closes itself.
class ViewerGate extends ConsumerWidget {
  const ViewerGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allowed = ref.watch(allowedAppModesProvider);
    if (allowed == null || allowed.contains(viewerMode)) return child;
    return Scaffold(
      appBar: AppBar(title: const Text('Race viewer')),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'The race viewer is off for skippers and crew while a race is '
            'running (RRS 41, outside help). It comes back once racing '
            'ends.',
            textAlign: TextAlign.center,
          ),
        ),
      ),
    );
  }
}
