import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mpyc_raceday/core/app_config.dart';
import 'package:mpyc_raceday/core/club_settings_store.dart';
import 'package:mpyc_raceday/core/theme.dart';
import 'package:mpyc_raceday/features/app_mode/application/mode_access.dart';
import 'package:mpyc_raceday/features/app_mode/data/app_mode.dart';
import 'package:mpyc_raceday/features/auth/data/auth_providers.dart';
import 'package:mpyc_raceday/features/auth/data/models/member.dart';
import 'package:url_launcher/url_launcher.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _notificationsEnabled = true;
  bool _deletingAccount = false;
  Uri? _clubspotPortalUri;

  @override
  void initState() {
    super.initState();
    _loadClubspotPortal();
  }

  Future<void> _loadClubspotPortal() async {
    try {
      final config = await ClubSettingsStore().get('clubspot');
      final enabled = config['enabled'] == true;
      final rawUrl = (config['portalUrl'] as String? ?? '').trim();
      final uri = Uri.tryParse(rawUrl);
      if (enabled && uri != null && uri.scheme == 'https' && mounted) {
        setState(() => _clubspotPortalUri = uri);
      }
    } catch (_) {
      // Keep the Member Portal hidden when Clubspot is not configured.
    }
  }

  Future<void> _openExternal(Uri uri, String fallbackMessage) async {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(fallbackMessage)),
      );
    }
  }

  Future<void> _handleDeleteAccount() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const _DeleteAccountDialog(),
    );

    if (confirmed != true || !mounted) return;
    setState(() => _deletingAccount = true);
    try {
      await ref.read(authRepositoryProvider).deleteAccount();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Your account has been deleted.')),
        );
        context.go('/login');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete account: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _deletingAccount = false);
    }
  }

  Future<void> _handleSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign Out'),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.secondary,
            ),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      final repo = ref.read(authRepositoryProvider);
      await repo.signOut();
      if (mounted) context.go('/login');
    }
  }

  void _editEmergencyContact(Member member) {
    final nameController =
        TextEditingController(text: member.emergencyContact.name);
    final phoneController =
        TextEditingController(text: member.emergencyContact.phone);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Emergency Contact'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: phoneController,
              decoration: const InputDecoration(labelText: 'Phone'),
              keyboardType: TextInputType.phone,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              final repo = ref.read(authRepositoryProvider);
              await repo.updateEmergencyContact(
                EmergencyContact(
                  name: nameController.text.trim(),
                  phone: phoneController.text.trim(),
                ),
              );
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Color _roleColor(MemberRole role) {
    switch (role) {
      case MemberRole.webAdmin:
        return Colors.red;
      case MemberRole.clubBoard:
        return Colors.purple;
      case MemberRole.rcChair:
        return Colors.blue;
      case MemberRole.skipper:
        return Colors.teal;
      case MemberRole.member:
        return Colors.blueGrey;
      case MemberRole.crew:
        return Colors.grey;
    }
  }

  String _roleDisplayName(MemberRole role) {
    switch (role) {
      case MemberRole.webAdmin:
        return 'Web Admin';
      case MemberRole.clubBoard:
        return 'Club Board';
      case MemberRole.rcChair:
        return 'RC Chair';
      case MemberRole.skipper:
        return 'Skipper';
      case MemberRole.member:
        return 'Member';
      case MemberRole.crew:
        return 'Crew';
    }
  }

  @override
  Widget build(BuildContext context) {
    final memberAsync = ref.watch(currentUserProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: memberAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (member) {
        if (member == null) {
          return const Center(child: Text('Not signed in'));
        }

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Profile header
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 40,
                      backgroundColor: AppColors.primary,
                      child: Text(
                        '${member.firstName.isNotEmpty ? member.firstName[0] : ''}${member.lastName.isNotEmpty ? member.lastName[0] : ''}'
                            .toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '${member.firstName} ${member.lastName}',
                      style:
                          Theme.of(context).textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                    ),
                    if (member.memberNumber.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Member #${member.memberNumber}',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: Colors.grey[600],
                            ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      children: member.roles.map((role) => Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: _roleColor(role).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _roleDisplayName(role),
                          style: TextStyle(
                            color: _roleColor(role),
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      )).toList(),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      member.membershipStatus,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Colors.grey[500],
                          ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            // App Mode switcher
            _AppModeCard(),
            const SizedBox(height: 12),

            // Member Portal (hidden until Clubspot integration is enabled)
            if (_clubspotPortalUri != null &&
                member.clubspotId.trim().isNotEmpty) ...[
              Card(
                child: ListTile(
                  leading: Icon(
                    Icons.open_in_browser,
                    color: AppColors.primary,
                  ),
                  title: const Text('Open Member Portal'),
                  subtitle: const Text('View your Clubspot member profile'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openExternal(
                    _clubspotPortalUri!,
                    'Could not open Member Portal.',
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Notification preferences
            Card(
              child: SwitchListTile(
                secondary:
                    Icon(Icons.notifications_outlined, color: AppColors.primary),
                title: const Text('Push Notifications'),
                subtitle: const Text('Receive race day reminders'),
                value: _notificationsEnabled,
                onChanged: (value) async {
                  setState(() => _notificationsEnabled = value);
                  final repo = ref.read(authRepositoryProvider);
                  await repo.updateNotificationPreferences(value);
                },
              ),
            ),
            const SizedBox(height: 12),

            // Emergency contact
            Card(
              child: ListTile(
                leading: Icon(Icons.emergency, color: AppColors.secondary),
                title: const Text('Emergency Contact'),
                subtitle: Text(
                  '${member.emergencyContact.name} — ${member.emergencyContact.phone}',
                ),
                trailing: const Icon(Icons.edit),
                onTap: () => _editEmergencyContact(member),
              ),
            ),
            // Privacy & Support
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(
                      Icons.privacy_tip_outlined,
                      color: AppColors.primary,
                    ),
                    title: const Text('Privacy Policy'),
                    subtitle: const Text('Data usage and deletion'),
                    trailing: const Icon(Icons.open_in_new, size: 18),
                    onTap: () => _openExternal(
                      Uri.parse('${AppConfig.siteUrl}/docs/privacy.html'),
                      'Could not open Privacy Policy.',
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Icon(
                      Icons.support_agent_outlined,
                      color: AppColors.primary,
                    ),
                    title: const Text('Help & Support'),
                    subtitle: const Text('Contact MPYC Race Day support'),
                    trailing: const Icon(Icons.open_in_new, size: 18),
                    onTap: () => _openExternal(
                      Uri.parse('${AppConfig.siteUrl}/docs/support.html'),
                      'Could not open Support page.',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Sign out
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _deletingAccount ? null : _handleSignOut,
                icon: const Icon(Icons.logout),
                label: const Text('Sign Out'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.secondary,
                  side: BorderSide(color: AppColors.secondary),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
              ),
            ),
            const SizedBox(height: 12),

            // Permanent account deletion (App Store & Google Play compliance)
            SizedBox(
              width: double.infinity,
              child: TextButton.icon(
                onPressed: _deletingAccount ? null : _handleDeleteAccount,
                icon: _deletingAccount
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.delete_forever_outlined),
                label: Text(
                  _deletingAccount ? 'Deleting Account...' : 'Delete Account',
                ),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.red.shade700,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ],
        );
      },
      ),
    );
  }
}

class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _confirmController = TextEditingController();

  @override
  void dispose() {
    _confirmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _confirmController.text.trim().toUpperCase() == 'DELETE';
    return AlertDialog(
      title: const Text('Delete Account'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'This permanently deletes your login, profile, club role '
            'assignments, and notification tokens. Historical race '
            'results remain anonymized.',
          ),
          const SizedBox(height: 12),
          const Text(
            'Type DELETE to confirm:',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _confirmController,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              hintText: 'DELETE',
              border: OutlineInputBorder(),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: ready ? () => Navigator.pop(context, true) : null,
          style: FilledButton.styleFrom(backgroundColor: Colors.red),
          child: const Text('Delete Forever'),
        ),
      ],
    );
  }
}

class _AppModeCard extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(effectiveAppModeProvider);
    final allowed = ref.watch(allowedAppModesProvider) ?? {mode};
    final modes = AppMode.values.where(allowed.contains).toList();

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            color: mode.color.withValues(alpha: 0.08),
            child: Row(
              children: [
                Icon(mode.icon, color: mode.color, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'App Mode',
                        style: TextStyle(
                          fontSize: 11,
                          color: Colors.grey.shade600,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      Text(
                        '${mode.label} Mode',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: mode.color,
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  onPressed: () => context.push('/mode-switcher'),
                  icon: const Icon(Icons.swap_horiz, size: 18),
                  label: const Text('Switch'),
                  style: FilledButton.styleFrom(
                    backgroundColor: mode.color,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],
            ),
          ),
          // Quick-switch row
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(
              children: modes.map((m) {
                final isActive = m == mode;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: Material(
                      color: isActive
                          ? m.color.withValues(alpha: 0.15)
                          : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: isActive
                            ? null
                            : () => setAppMode(ref, m),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Column(
                            children: [
                              Icon(m.icon,
                                  size: 20,
                                  color: isActive ? m.color : Colors.grey),
                              const SizedBox(height: 2),
                              Text(
                                m == AppMode.raceCommittee ? 'RC' : m.label,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: isActive
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                  color: isActive ? m.color : Colors.grey,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
