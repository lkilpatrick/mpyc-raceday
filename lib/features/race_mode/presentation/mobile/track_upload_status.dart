import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/backend_providers.dart';
import '../../../../core/race_day_providers.dart';
import '../../application/pending_tracks.dart';

final _savedTracks = FutureProvider.autoDispose<List<PendingTrack>>((ref) {
  final store = ref.watch(pendingTrackStoreProvider);
  final sub = store.changes.listen((_) => ref.invalidateSelf());
  ref.onDispose(sub.cancel);
  return store.all();
});

/// A refused upload can arrive after leaving the race or restarting the app.
/// Show only the signed-in skipper's unresolved tracks, never their GPS data.
class PendingTrackNotices extends ConsumerWidget {
  const PendingTrackNotices({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tracks = ref.watch(_savedTracks).value ?? [];
    if (tracks.isEmpty) return const SizedBox.shrink();
    final club = ref.watch(currentClubIdProvider);
    final user = ref.watch(currentUidProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final track in tracks)
          if (track.belongsTo(club, user) &&
              (track.refused || track.summary != null))
            Card(
              key: ValueKey(track.key),
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    Text(
                      _label(track),
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    TrackUploadStatus(trackKey: track.key, uploaded: false),
                  ],
                ),
              ),
            ),
      ],
    );
  }

  String _label(PendingTrack track) {
    final date =
        track.summary?.finishedAt ?? track.points.lastOrNull?.recordedAt;
    return [
      if (track.sailNumber.isNotEmpty)
        'Sail ${track.sailNumber}'
      else
        'Race track',
      if (date != null) DateFormat.yMMMd().add_jm().format(date.toLocal()),
    ].join(' · ');
  }
}

/// Both racing screens stay in sync with background delivery while open.
class TrackUploadStatus extends ConsumerStatefulWidget {
  const TrackUploadStatus({
    super.key,
    required this.trackKey,
    required this.uploaded,
  });

  final String trackKey;
  final bool uploaded;

  @override
  ConsumerState<TrackUploadStatus> createState() => _TrackUploadStatusState();
}

class _TrackUploadStatusState extends ConsumerState<TrackUploadStatus> {
  bool _busy = false;

  bool _owns(PendingTrack track) =>
      mounted &&
      track.belongsTo(
        ref.read(currentClubIdProvider),
        ref.read(currentUidProvider),
      );

  Future<void> _retry() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await resendPendingTracks(
        ref.read(trackingRepositoryProvider),
        ref.read(pendingTrackStoreProvider),
        canUpload: _owns,
        retryKey: widget.trackKey,
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not retry the upload. Check your connection.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pending = widget.uploaded
        ? const AsyncData<PendingTrack?>(null)
        : ref.watch(pendingTrackProvider(widget.trackKey));
    final uploaded = pending.asData != null && pending.value == null;
    final refused = pending.value?.refused == true;
    final colors = Theme.of(context).colorScheme;
    final message = switch ((uploaded, refused, pending.hasError)) {
      (true, _, _) => 'Track uploaded',
      (_, _, true) => 'Unable to check the upload',
      (_, true, _) => 'Upload refused. Your track is still on this phone.',
      _ => 'Track saved on this phone. Waiting to sync.',
    };
    final color = refused || pending.hasError ? colors.error : colors.primary;
    return Semantics(
      liveRegion: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            uploaded ? Icons.check_circle : Icons.cloud_off_outlined,
            size: 36,
            color: color,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: color, fontWeight: FontWeight.bold),
          ),
          if (refused && _owns(pending.value!))
            TextButton(
              onPressed: _busy ? null : _retry,
              child: Text(_busy ? 'Retrying…' : 'Retry upload'),
            ),
        ],
      ),
    );
  }
}
