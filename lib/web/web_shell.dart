import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mpyc_raceday/core/app_config.dart';
import 'package:mpyc_raceday/core/club_branding_provider.dart';
import 'package:mpyc_raceday/features/auth/data/auth_providers.dart';
import 'package:mpyc_raceday/features/auth/presentation/club_accounts.dart';
import 'package:mpyc_raceday/routing/route_access.dart';
import 'package:mpyc_raceday/web/layouts/web_scaffold.dart';
import 'package:mpyc_raceday/web/navigation/web_sidebar.dart';

class WebShell extends ConsumerStatefulWidget {
  const WebShell({super.key, required this.activeRoute, required this.child});

  final String activeRoute;
  final Widget child;

  @override
  ConsumerState<WebShell> createState() => _WebShellState();
}

class _WebShellState extends ConsumerState<WebShell> {
  bool _isCollapsed = false;
  bool _autoCollapsed = false;

  void _toggleSidebar() {
    setState(() {
      _isCollapsed = !_isCollapsed;
      _autoCollapsed = false; // manual override
    });
  }

  /// The routed page, or a lock message if the user's roles don't allow it.
  Widget _buildBody() {
    final userRoles = ref.watch(currentRolesProvider);
    if (!hasWebRouteAccess(widget.activeRoute, userRoles)) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_outline, size: 48, color: Colors.grey),
            SizedBox(height: 12),
            Text(
              'You do not have permission to access this page.',
              style: TextStyle(fontSize: 16, color: Colors.grey),
            ),
          ],
        ),
      );
    }
    // Wide admin tables and filters need room even in a phone browser.
    if (const {
      '/members',
      '/event-checkins',
      '/race-events',
      '/crew-management',
      '/reports',
      '/checklists-history',
      '/maintenance-manage',
      '/incidents',
      '/weather-logs',
      '/fleet-management',
      '/maintenance-reports',
    }.contains(widget.activeRoute)) {
      return LayoutBuilder(
        builder: (_, size) {
          if (size.maxWidth >= 1000) return widget.child;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(width: 1000, child: widget.child),
          );
        },
      );
    }
    return widget.child;
  }

  Future<void> _handleSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign Out'),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    if (!mounted) return;

    await ref.read(authRepositoryProvider).signOut();

    if (!mounted) return;
    context.go('/web-login');
  }

  @override
  Widget build(BuildContext context) {
    final branding = ref.watch(clubBrandingProvider);
    final userRoles = ref.watch(currentRolesProvider);
    final memberAsync = ref.watch(currentUserProvider);

    // Role guard: once member data loads, verify web dashboard access
    final member = memberAsync.value;
    if (member != null && !member.canAccessWebDashboard) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go('/no-access');
      });
      return const SizedBox.shrink();
    }

    // Auto-collapse sidebar on tablet-width screens (<1024px)
    final width = MediaQuery.sizeOf(context).width;
    if (width < 1024 && !_isCollapsed && !_autoCollapsed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _isCollapsed = true;
            _autoCollapsed = true;
          });
        }
      });
    } else if (width >= 1024 && _autoCollapsed && _isCollapsed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          setState(() {
            _isCollapsed = false;
            _autoCollapsed = false;
          });
        }
      });
    }

    final activeItem = webNavItems.firstWhere(
      (item) => item.route == widget.activeRoute,
      orElse: () => webNavItems.first,
    );

    final userName = member != null
        ? '${member.firstName} ${member.lastName}'.trim()
        : null;
    final userInitials = member != null
        ? '${member.firstName.isNotEmpty ? member.firstName[0] : ''}${member.lastName.isNotEmpty ? member.lastName[0] : ''}'
        : null;

    return WebScaffold(
      title: AppConfig.localDemo ? 'Race Day Demo' : branding.appTitle,
      logoAsset: branding.logoAsset,
      onAccounts: AppConfig.useSupabase && member?.isWebAdmin == true
          ? () => showDialog<void>(
              context: context,
              builder: (context) => Dialog(
                child: SizedBox(
                  width: 520,
                  height: 580,
                  child: Column(
                    children: [
                      const Expanded(child: ClubAccounts()),
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                ),
              ),
            )
          : null,
      isSidebarCollapsed: _isCollapsed,
      onToggleSidebar: _toggleSidebar,
      userName: userName,
      userInitials: userInitials,
      onSignOut: _handleSignOut,
      sidebar: WebSidebar(
        activeRoute: activeItem.route,
        isCollapsed: width >= 700 && _isCollapsed,
        onSelected: (item) {
          if (width < 700) Navigator.of(context).pop();
          context.go(item.route);
        },
        userRoles: userRoles,
        onSignOut: _handleSignOut,
      ),
      body: _buildBody(),
    );
  }
}
