import 'package:flutter/material.dart';
import 'package:raceday_ui/raceday_ui.dart';

class WebScaffold extends StatelessWidget {
  const WebScaffold({
    super.key,
    required this.title,
    this.logoAsset,
    required this.sidebar,
    required this.body,
    required this.isSidebarCollapsed,
    required this.onToggleSidebar,
    this.userName,
    this.userInitials,
    this.onSignOut,
    this.onAccounts,
  });

  /// Header text, e.g. the club's app title.
  final String title;

  /// Club burgee/logo asset shown before the title.
  final String? logoAsset;
  final Widget sidebar;
  final Widget body;
  final bool isSidebarCollapsed;
  final VoidCallback onToggleSidebar;
  final String? userName;
  final String? userInitials;
  final VoidCallback? onSignOut;
  final VoidCallback? onAccounts;

  @override
  Widget build(BuildContext context) {
    final c = context.raceColors;
    final compact = MediaQuery.sizeOf(context).width < 700;
    return Scaffold(
      drawer: compact
          ? Drawer(
              backgroundColor: c.sidebarBackground,
              child: SafeArea(child: sidebar),
            )
          : null,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: c.primary,
        surfaceTintColor: Colors.white,
        elevation: 1,
        shadowColor: Colors.black26,
        toolbarHeight: 56,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (logoAsset != null)
              Image.asset(
                logoAsset!,
                height: 36,
                errorBuilder: (context, error, stackTrace) =>
                    Icon(Icons.sailing, color: c.primary),
              )
            else
              Icon(Icons.sailing, color: c.primary),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 18,
                  letterSpacing: 0.5,
                  color: c.primary,
                ),
              ),
            ),
          ],
        ),
        actions: [
          if (onAccounts != null)
            IconButton(
              onPressed: onAccounts,
              icon: const Icon(Icons.manage_accounts_outlined),
              tooltip: 'Club access',
            ),
          const SizedBox(width: 4),
          PopupMenuButton<String>(
            offset: const Offset(0, 48),
            onSelected: (value) {
              if (value == 'sign_out') onSignOut?.call();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                enabled: false,
                child: Text(
                  userName ?? 'User',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'sign_out',
                child: Row(
                  children: [
                    Icon(Icons.logout, size: 18, color: c.danger),
                    const SizedBox(width: 8),
                    Text('Sign Out', style: TextStyle(color: c.danger)),
                  ],
                ),
              ),
            ],
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: c.primary,
                    child: Text(
                      userInitials ?? '?',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 8),
                    Text(
                      userName ?? 'User',
                      style: const TextStyle(fontSize: 13),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.arrow_drop_down, size: 18),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
      body: Row(
        children: [
          if (!compact)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: isSidebarCollapsed ? 72 : 260,
              decoration: BoxDecoration(
                color: c.sidebarBackground,
                border: Border(right: BorderSide(color: c.accent, width: 2)),
              ),
              child: Column(
                children: [
                  // Collapse toggle
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      onPressed: onToggleSidebar,
                      icon: Icon(
                        isSidebarCollapsed
                            ? Icons.chevron_right
                            : Icons.chevron_left,
                        color: Colors.white70,
                      ),
                    ),
                  ),
                  Expanded(child: sidebar),
                ],
              ),
            ),
          Expanded(
            child: Container(
              color: c.surface,
              child: Padding(
                padding: EdgeInsets.all(compact ? 6 : 16),
                child: body,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
