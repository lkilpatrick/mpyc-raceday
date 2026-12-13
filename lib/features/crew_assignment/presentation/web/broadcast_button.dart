import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpyc_raceday/core/backend_providers.dart';

class BroadcastButton extends ConsumerStatefulWidget {
  const BroadcastButton({required this.eventId, super.key});
  final String eventId;

  @override
  ConsumerState<BroadcastButton> createState() => _BroadcastButtonState();
}

class _BroadcastButtonState extends ConsumerState<BroadcastButton> {
  bool busy = false;

  Future<void> manage() async {
    setState(() => busy = true);
    try {
      final db = ref.read(supabaseClientProvider);
      final event = widget.eventId;
      final active =
          await db.rpc('manage_race_broadcast', params: {'p_event': event})
              as bool;
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            active ? 'Stop public broadcast?' : 'Broadcast this race?',
          ),
          content: Text(
            active
                ? 'Spectator screens will clear on the next refresh.'
                : 'Anyone can see the event name and current course marks immediately. Anonymous boat positions collected from now on are delayed at least five minutes. This replaces any other broadcast and expires in 12 hours.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(active ? 'Stop broadcast' : 'Start broadcast'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await db.rpc(
        'manage_race_broadcast',
        params: {'p_event': event, 'p_enable': !active},
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              active ? 'Broadcast stopped.' : 'Broadcast started at /watch/.',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not manage the broadcast. Check your RC or administrator access.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ActionChip(
    avatar: const Icon(Icons.cast, size: 18),
    label: const Text('Public broadcast'),
    onPressed: busy ? null : manage,
  );
}
