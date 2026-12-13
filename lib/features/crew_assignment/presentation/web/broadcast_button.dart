import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpyc_raceday/core/backend_providers.dart';

class BroadcastButton extends ConsumerStatefulWidget {
  const BroadcastButton({
    required this.eventId,
    this.replay = false,
    super.key,
  });
  final String eventId;
  final bool replay;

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
      final replay = widget.replay;
      final rpc = replay ? 'manage_race_replay' : 'manage_race_broadcast';
      final active = await db.rpc(rpc, params: {'p_event': event}) as bool;
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            replay
                ? (active ? 'Remove public replay?' : 'Publish race replay?')
                : (active ? 'Stop public broadcast?' : 'Broadcast this race?'),
          ),
          content: Text(
            replay
                ? (active
                      ? 'This race will disappear from the public archive.'
                      : 'Anyone can see the race name, season, course marks and anonymized boat positions after you publish.')
                : active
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
              child: Text(
                replay
                    ? (active ? 'Remove replay' : 'Publish replay')
                    : (active ? 'Stop broadcast' : 'Start broadcast'),
              ),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
      await db.rpc(rpc, params: {'p_event': event, 'p_enable': !active});
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              replay
                  ? (active
                        ? 'Replay removed.'
                        : 'Replay published in Past race replays.')
                  : (active
                        ? 'Broadcast stopped.'
                        : 'Broadcast started at /watch/.'),
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.replay
                  ? 'Could not manage the replay. Check your access and make sure the finalized race has recorded positions.'
                  : 'Could not manage the broadcast. Check your RC or administrator access.',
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
    label: Text(widget.replay ? 'Public replay' : 'Public broadcast'),
    onPressed: busy ? null : manage,
  );
}
