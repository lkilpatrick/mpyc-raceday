import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// The root widget, configured per entrypoint with its router and themes.
///
/// It deliberately imports no routers itself, so the web entrypoint does not
/// pull in mobile screens and vice versa.
class RaceDayApp extends StatelessWidget {
  const RaceDayApp({
    super.key,
    required this.router,
    required this.title,
    required this.theme,
    this.darkTheme,
    this.wrap,
  });

  final GoRouter router;
  final String title;
  final ThemeData theme;
  final ThemeData? darkTheme;

  /// Optional wrapper around every page (e.g. mobile network banner).
  final Widget Function(Widget child)? wrap;

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: title,
      debugShowCheckedModeBanner: false,
      theme: theme,
      darkTheme: darkTheme,
      routerConfig: router,
      builder: (context, child) {
        if (child == null) return const SizedBox.shrink();
        return wrap?.call(child) ?? child;
      },
    );
  }
}
