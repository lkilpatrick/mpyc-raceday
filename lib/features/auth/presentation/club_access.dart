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

final recoveryError = ValueNotifier<bool>(false);
final recoveryUser = ValueNotifier<String?>(null);

/// Do not construct protected routers or their data listeners before approval.
class ClubAccess extends ConsumerWidget {
  const ClubAccess({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ValueListenableBuilder<String?>(
      valueListenable: recoveryUser,
      builder: (context, recovering, _) =>
          Consumer(builder: (context, inner, _) => _content(inner, recovering)),
    );
  }

  Widget _content(WidgetRef ref, String? recovering) {
    final brand = ref.watch(clubBrandingProvider);
    final user = ref.watch(backend.authUserProvider);
    final id = user.value?.id;
    Widget page;
    if (user.isLoading) {
      page = const CircularProgressIndicator();
    } else if (id == null || user.hasError) {
      page = const AccountForm();
    } else if (recovering == id) {
      page = AccountForm(
        recovery: true,
        onDone: () => recoveryUser.value = null,
      );
    } else {
      final member = ref.watch(currentUserProvider);
      final current = member.value;
      if (member.isLoading) {
        page = const CircularProgressIndicator();
      } else if (!member.hasError &&
          current != null &&
          (!kIsWeb || current.canAccessWebDashboard)) {
        if (AppConfig.clubSlug == 'mpyc') {
          return KeyedSubtree(key: ValueKey(id), child: child);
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
          ],
        );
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

class _Logout extends ConsumerWidget {
  const _Logout();
  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton(
    onPressed: () => ref.read(authRepositoryProvider).signOut(),
    child: const Text('Sign out'),
  );
}

class AccountForm extends ConsumerStatefulWidget {
  const AccountForm({super.key, this.recovery = false, this.onDone});
  final bool recovery;
  final VoidCallback? onDone;
  @override
  ConsumerState<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends ConsumerState<AccountForm> {
  final email = TextEditingController();
  final password = TextEditingController();
  late AccountAction action = widget.recovery
      ? AccountAction.recover
      : kIsWeb && Uri.base.queryParameters['reset'] == '1'
      ? AccountAction.reset
      : AccountAction.login;
  bool busy = false;
  String? message = recoveryError.value
      ? 'This reset link could not be verified. Request a new link in this browser.'
      : null;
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
          await ref.read(authRepositoryProvider).sendPasswordReset(address);
          if (!mounted) return;
          select(AccountAction.login);
          message =
              'If your account exists, check your email for a password reset link.';
        case AccountAction.recover:
          await service.updatePassword(secret);
          recoveryError.value = false;
          if (mounted) widget.onDone?.call();
      }
    } on AuthException catch (e) {
      message = switch (e.code) {
        'invalid_credentials' => 'Invalid email or password.',
        'email_not_confirmed' => 'Verify your email before signing in.',
        'weak_password' => 'Choose a stronger password.',
        'over_email_send_rate_limit' ||
        'over_request_rate_limit' => 'Please wait before trying again.',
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
                    'Verify your email, then a club administrator can assign your role.',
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
                TextButton(
                  onPressed: busy ? null : () => select(AccountAction.signup),
                  child: const Text('Create account'),
                ),
                TextButton(
                  onPressed: busy ? null : resetPassword,
                  child: const Text('Forgot password?'),
                ),
              ] else if (!widget.recovery)
                TextButton(
                  onPressed: busy ? null : () => select(AccountAction.login),
                  child: const Text('Back to sign in'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
