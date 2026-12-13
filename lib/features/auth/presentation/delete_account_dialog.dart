import 'package:flutter/material.dart';

/// Confirmation for permanent, self-service account deletion.
///
/// Shows a prominent warning that deletion cannot be undone and that a club
/// admin will have to set the account up again, and only enables the delete
/// button once the user types DELETE. Returns true when the user confirms.
Future<bool> confirmAccountDeletion(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const DeleteAccountDialog(),
    ) ==
    true;

class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({super.key});

  static const confirmWord = 'DELETE';

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _confirmController = TextEditingController();

  @override
  void dispose() {
    _confirmController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final danger = Colors.red.shade700;
    final ready =
        _confirmController.text.trim().toUpperCase() ==
        DeleteAccountDialog.confirmWord;
    return AlertDialog(
      icon: Icon(Icons.warning_amber_rounded, color: danger, size: 48),
      title: const Text('Delete your account?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                border: Border.all(color: danger, width: 2),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'This is permanent and cannot be undone.',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: danger,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'A club admin will need to recreate your account '
                    'and assign your roles again before you can sign in.',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: Colors.red.shade900,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Your login, profile, club roles, notification settings and '
              'device tokens are deleted right away. Nobody can restore '
              'them, including the club. Race results already published '
              'stay with the club and are no longer linked to you.',
            ),
            const SizedBox(height: 16),
            const Text(
              'Type ${DeleteAccountDialog.confirmWord} to confirm:',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('delete-account-confirm'),
              controller: _confirmController,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                hintText: DeleteAccountDialog.confirmWord,
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Keep my account'),
        ),
        FilledButton(
          onPressed: ready ? () => Navigator.pop(context, true) : null,
          style: FilledButton.styleFrom(backgroundColor: danger),
          child: const Text('Delete Forever'),
        ),
      ],
    );
  }
}
