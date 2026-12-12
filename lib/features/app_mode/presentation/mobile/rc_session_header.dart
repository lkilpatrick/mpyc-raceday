import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/app_config.dart';
import '../../../../core/backend_providers.dart';
import '../../../rc_race/data/models/race_session.dart';
import '../../../rc_race/presentation/rc_race_providers.dart';

(String, Color) rcStatus(RaceSessionStatus? status) {
  final color = switch (status) {
    RaceSessionStatus.setup => Colors.orange,
    RaceSessionStatus.checkinOpen => Colors.teal,
    RaceSessionStatus.startPending => Colors.amber,
    RaceSessionStatus.running => Colors.green,
    RaceSessionStatus.scoring => Colors.blue,
    RaceSessionStatus.review => Colors.purple,
    RaceSessionStatus.finalized => Colors.indigo,
    RaceSessionStatus.abandoned => Colors.red,
    null => Colors.grey,
  };
  return (
    status == RaceSessionStatus.finalized ? 'Complete' : status?.label ?? '',
    color,
  );
}

class RcSessionFeedback extends ConsumerWidget {
  const RcSessionFeedback({super.key, required this.failed});
  final bool failed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!failed) return const Center(child: CircularProgressIndicator());
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            AppConfig.useSupabase
                ? 'Unable to load today’s race. Check club sign-in and connection.'
                : 'Unable to load today’s race.',
          ),
          TextButton(
            onPressed: () {
              if (AppConfig.useSupabase) ref.invalidate(currentClubProvider);
              ref.invalidate(todaysSessionProvider);
            },
            child: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
