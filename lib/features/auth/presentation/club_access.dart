import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpyc_raceday/core/app_config.dart';
import 'package:mpyc_raceday/core/backend_providers.dart' as backend;
import 'package:mpyc_raceday/core/club_branding_provider.dart';
import 'package:mpyc_raceday/features/auth/data/auth_providers.dart';
import 'package:mpyc_raceday/features/auth/presentation/club_accounts.dart';
import 'package:raceday_ui/raceday_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

enum AccountAction { login, signup, reset, recover }

/// A recovery callback is separate from any restored sign-in. Never use an
/// existing session as evidence that a reset link was verified.
class RecoveryEntry {
  const RecoveryEntry.request({this.message}) : verifiedId = null;
  const RecoveryEntry.verified(this.verifiedId) : message = null;

  final String? message;
  final String? verifiedId;

  static const invalid = RecoveryEntry.request(
    message:
        'This reset link is invalid or has expired. Request a new link and open the newest email in this browser.',
  );

  static Future<RecoveryEntry?> resolve(
    Uri uri,
    Future<String?> Function(String code) verify,
  ) async {
    final params = uri.queryParameters;
    if (params['recovery'] != '1') {
      return params['reset'] == '1' ? const RecoveryEntry.request() : null;
    }
    final code = params['code'];
    if (params.containsKey('error') ||
        params.containsKey('error_code') ||
        code == null ||
        code.trim().isEmpty) {
      return invalid;
    }
    try {
      final id = await verify(code).timeout(const Duration(seconds: 15));
      return id == null || id.isEmpty ? invalid : RecoveryEntry.verified(id);
    } on AuthException {
      return invalid;
    } catch (_) {
      return const RecoveryEntry.request(
        message:
            'Could not verify this link. Check your connection and request a new one.',
      );
    }
  }
}

/// Do not construct protected routers or their data listeners before approval.
class ClubAccess extends ConsumerStatefulWidget {
  const ClubAccess({super.key, required this.child, this.recovery});
  final Widget child;
  final RecoveryEntry? recovery;
  @override
  ConsumerState<ClubAccess> createState() => _ClubAccessState();
}

class _ClubAccessState extends ConsumerState<ClubAccess> {
  late RecoveryEntry? entry = widget.recovery;

  @override
  Widget build(BuildContext context) {
    final brand = ref.watch(clubBrandingProvider);
    final flow = entry;
    Widget page;
    if (flow != null) {
      final verifiedId = flow.verifiedId;
      final valid =
          verifiedId != null &&
          ref.watch(backend.authServiceProvider).currentUser?.id == verifiedId;
      page = AccountForm(
        key: const ValueKey('reset'),
        verifiedId: valid ? verifiedId : null,
        requestReset: !valid,
        initialMessage: !valid && verifiedId != null
            ? RecoveryEntry.invalid.message
            : flow.message,
        onDone: () => setState(() => entry = null),
      );
    } else {
      final user = ref.watch(backend.authUserProvider);
      final id = user.value?.id;
      final device = user.value?.testDevice;
      if (user.isLoading) {
        page = const CircularProgressIndicator();
      } else if (id == null || user.hasError) {
        page = const AccountForm();
      } else if (device != null) {
        page = _TestAccess(device: device);
      } else {
        final member = ref.watch(currentUserProvider);
        final current = member.value;
        if (member.isLoading) {
          page = const CircularProgressIndicator();
        } else if (!member.hasError &&
            current != null &&
            (!kIsWeb || current.canAccessWebDashboard)) {
          if (AppConfig.clubSlug == 'mpyc') {
            return KeyedSubtree(key: ValueKey(id), child: widget.child);
          }
          page = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(brand.clubName),
              Text(current.displayName),
              if (current.isWebAdmin) const Expanded(child: ClubAccounts()),
              const _Logout(),
            ],
          );
        } else {
          page = Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.lock_outline, size: 42, color: brand.primary),
              const SizedBox(height: 16),
              Text(
                brand.appTitle,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: brand.primary,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                member.hasError
                    ? 'Could not check club access. Please retry.'
                    : current == null
                    ? 'Your account needs a role from a club administrator.'
                    : 'Your role allows mobile access only.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {
                  ref.invalidate(currentUserProvider);
                  ref.invalidate(backend.currentClubProvider);
                },
                child: const Text('Check access'),
              ),
              const _Logout(),
              if (current == null && !member.hasError) const _DeletePendingAccount(),
            ],
          );
        }
      }
    }
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: brand.appTitle,
      theme: buildRaceDayTheme(brand),
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: page,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Uri _displayUrl(String path) =>
    (kIsWeb ? Uri.base : Uri.parse(AppConfig.siteUrl)).resolve(path);

class _TestAccess extends StatelessWidget {
  const _TestAccess({required this.device});
  final int device;

  @override
  Widget build(BuildContext context) {
    final role = switch (device) {
      >= 1 && <= 6 => 'Skipper',
      >= 7 && <= 10 => 'Crew',
      11 => 'RC start boat',
      12 => 'RC finish boat',
      _ => 'Spectator',
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.sailing, size: 56),
        Text(
          'Course 29 simulation',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        Text('Device $device / $role'),
        const Text('Test access only. No club records or real race controls.'),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () => launchUrl(
            _displayUrl(
              '/watch/?demo=1&device=$device&screen=${device == 14 ? 2 : 1}',
            ),
            webOnlyWindowName: '_self',
          ),
          child: const Text('Open simulated race'),
        ),
        const _Logout(),
      ],
    );
  }
}

class _Logout extends ConsumerWidget {
  const _Logout();
  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton(
    onPressed: () => ref.read(authRepositoryProvider).signOut(),
    child: const Text('Sign out'),
  );
}

class _DeletePendingAccount extends ConsumerStatefulWidget {
  const _DeletePendingAccount();

  @override
  ConsumerState<_DeletePendingAccount> createState() =>
      _DeletePendingAccountState();
}

class _DeletePendingAccountState extends ConsumerState<_DeletePendingAccount> {
  bool _busy = false;

  Future<void> _confirmAndDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete account?'),
        content: const Text(
          'This permanently removes your unapproved account and login credentials.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).deleteAccount();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not delete account. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: _busy ? null : _confirmAndDelete,
    style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
    child: Text(_busy ? 'Deleting account...' : 'Delete account'),
  );
}

class AccountForm extends ConsumerStatefulWidget {
  const AccountForm({
    super.key,
    this.verifiedId,
    this.requestReset = false,
    this.initialMessage,
    this.onDone,
  });
  final String? verifiedId;
  bool get recovery => verifiedId != null;
  final bool requestReset;
  final String? initialMessage;
  final VoidCallback? onDone;
  @override
  ConsumerState<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<AccountForm> {
  final email = TextEditingController();
  final password = TextEditingController();
  late AccountAction action = widget.recovery
      ? AccountAction.recover
      : widget.requestReset
      ? AccountAction.reset
      : AccountAction.login;
  bool busy = false;
  late String? message = widget.initialMessage;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  void select(AccountAction next) => setState(() {
    action = next;
    password.clear();
    message = null;
  });

  Future<void> resetPassword() async {
    if (kIsWeb) {
      select(AccountAction.reset);
      return;
    }
    // Keep the PKCE verifier and the email callback in the same browser.
    if (!await launchUrl(
          Uri.parse('${AppConfig.siteUrl}/?reset=1'),
          mode: LaunchMode.externalApplication,
        ) &&
        mounted) {
      setState(() => message = 'Open the club website to reset your password.');
    }
  }

  Future<void> submit() async {
    if (busy) return;
    final address = email.text.trim();
    final secret = password.text;
    if (action != AccountAction.recover &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(address)) {
      setState(() => message = 'Enter a valid email address.');
      return;
    }
    if (action != AccountAction.reset &&
        (secret.isEmpty ||
            (action != AccountAction.login && secret.length < 8))) {
      setState(
        () => message = action == AccountAction.login
            ? 'Enter your password.'
            : 'Use at least 8 characters.',
      );
      return;
    }
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final service = ref.read(backend.authServiceProvider);
      switch (action) {
        case AccountAction.login:
          await service.signInWithPassword(address, secret);
        case AccountAction.signup:
          await service.signUpWithPassword(address, secret);
          if (!mounted) return;
          select(AccountAction.login);
          message =
              'Check your email to verify your account. Your club assigns access after verification.';
        case AccountAction.reset:
          await ref
              .read(authRepositoryProvider)
              .sendPasswordReset(address)
              .timeout(const Duration(seconds: 15));
          if (!mounted) return;
          if (!widget.requestReset) select(AccountAction.login);
          message =
              'If your account exists, open the newest reset link in this browser. Each link works once.';
        case AccountAction.recover:
          if (service.currentUser?.id != widget.verifiedId) {
            message = 'Your session changed. Request a new link.';
            return;
          }
          await service
              .updatePassword(secret)
              .timeout(const Duration(seconds: 15));
          if (mounted) widget.onDone?.call();
      }
    } on AuthException catch (e) {
      message = switch (e.code) {
        'invalid_credentials' => 'Invalid email or password.',
        'email_not_confirmed' => 'Verify your email before signing in.',
        'weak_password' => 'Choose a stronger password.',
        'over_email_send_rate_limit' =>
          'The email limit has been reached. No new email was sent. Try again later or contact your club administrator.',
        'over_request_rate_limit' =>
          'Too many requests. Please wait before trying again.',
        'email_address_not_authorized' =>
          'Email delivery is restricted. Contact your club administrator.',
        _ =>
          'Unable to complete this request. Check your details and try again.',
      };
    } catch (_) {
      message = 'Unable to connect. Please try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final brand = ref.watch(clubBrandingProvider);
    final title = switch (action) {
      AccountAction.login => 'Sign in',
      AccountAction.signup => 'Create account',
      AccountAction.reset => 'Send reset link',
      AccountAction.recover => 'Save new password',
    };
    return SingleChildScrollView(
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (brand.logoAsset?.isNotEmpty == true)
                Image.asset(brand.logoAsset!, height: 76)
              else
                Icon(Icons.sailing, size: 54, color: brand.primary),
              const SizedBox(height: 18),
              Text(
                brand.appTitle,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              Text(brand.clubName, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              if (action == AccountAction.signup)
                const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: Text(
                    'Verify your email, then a club administrator must approve your membership.',
                  ),
                ),
              if (!widget.recovery)
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Email'),
                  textInputAction: TextInputAction.next,
                ),
              if (action != AccountAction.reset) ...[
                const SizedBox(height: 14),
                TextField(
                  controller: password,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: [
                    action == AccountAction.login
                        ? AutofillHints.password
                        : AutofillHints.newPassword,
                  ],
                  decoration: InputDecoration(
                    labelText: widget.recovery ? 'New password' : 'Password',
                  ),
                  onSubmitted: (_) => submit(),
                ),
              ],
              if (message != null)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Text(message!),
                ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: busy ? null : submit,
                child: Text(busy ? 'Please wait...' : title),
              ),
              if (action == AccountAction.login) ...[
                OutlinedButton.icon(
                  icon: const Icon(Icons.sailing_outlined),
                  label: const Text('Watch race · 5 min delay'),
                  onPressed: () async {
                    final destination = kIsWeb
                        ? Uri.base.resolve('/watch/')
                        : Uri.parse('${AppConfig.siteUrl}/watch/');
                    if (!await launchUrl(
                          destination,
                          webOnlyWindowName: '_self',
                        ) &&
                        mounted) {
                      setState(
                        () => message =
                            'Open the club website to watch the race.',
                      );
                    }
                  },
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(
                      child: TextButton(
                        onPressed: () => launchUrl(
                          _displayUrl('/watch/?replays=1'),
                          webOnlyWindowName: '_self',
                        ),
                        child: const Text(
                          'Past race replays',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    if (AppConfig.clubSlug == 'mpyc')
                      Flexible(
                        child: TextButton(
                          onPressed: () => launchUrl(
                            _displayUrl('/watch/?demo=1'),
                            webOnlyWindowName: '_self',
                          ),
                          child: const Text(
                            'Play Course 29 demo',
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ),
                  ],
                ),
                TextButton(
                  onPressed: busy ? null : () => select(AccountAction.signup),
                  child: const Text('Create account'),
                ),
                TextButton(
                  onPressed: busy ? null : resetPassword,
                  child: const Text('Forgot password?'),
                ),
                if (AppConfig.clubSlug == 'mpyc') ...[
                  const Divider(height: 32),
                  Text(
                    'Learn more',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    icon: const Icon(Icons.menu_book_outlined),
                    label: const Text('Docs'),
                    onPressed: () => launchUrl(
                      _displayUrl('/docs/'),
                      webOnlyWindowName: '_self',
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      TextButton(
                        onPressed: () => launchUrl(
                          _displayUrl('/docs/privacy.html'),
                          webOnlyWindowName: '_self',
                        ),
                        child: const Text('Privacy'),
                      ),
                      TextButton(
                        onPressed: () => launchUrl(
                          _displayUrl('/docs/support.html'),
                          webOnlyWindowName: '_self',
                        ),
                        child: const Text('Support'),
                      ),
                    ],
                  ),
                ],
              ] else
                TextButton(
                  onPressed: busy
                      ? null
                      : widget.onDone ?? () => select(AccountAction.login),
                  child: Text(widget.recovery ? 'Cancel' : 'Back to sign in'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
