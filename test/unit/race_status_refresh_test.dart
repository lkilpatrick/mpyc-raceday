import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/race_day_providers.dart';
import 'package:mpyc_raceday/features/boat_checkin/data/models/boat_checkin.dart';
import 'package:mpyc_raceday/features/boat_checkin/domain/boat_checkin_repository.dart';
import 'package:mpyc_raceday/features/boat_checkin/presentation/boat_checkin_providers.dart';
import 'package:raceday_domain/data.dart' show RaceEvent, RaceSessionStatus;

/// Realtime never delivers deletes to a filtered stream, so after a reset
/// (here or on another phone) the check-in list must start over.
void main() {
  test('check-ins are reloaded when the race changes status', () async {
    final events = StreamController<RaceEvent?>();
    final repo = _Checkins();
    final container = ProviderContainer(
      overrides: [
        raceEventProvider('e1').overrideWith((ref) => events.stream),
        boatCheckinRepositoryProvider.overrideWithValue(repo),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(events.close);
    container.listen(eventCheckinsProvider('e1'), (_, _) {});

    RaceEvent event(RaceSessionStatus s) => RaceEvent(
      id: 'e1',
      clubId: 'c',
      name: 'Race',
      eventDate: DateTime(2026, 12, 13),
      sessionStatus: s,
    );

    events.add(event(RaceSessionStatus.abandoned));
    await pumpEventQueue();
    final before = repo.subscriptions;
    events.add(event(RaceSessionStatus.abandoned)); // same status
    await pumpEventQueue();
    expect(repo.subscriptions, before);

    events.add(event(RaceSessionStatus.setup)); // reset
    await pumpEventQueue();
    container.read(eventCheckinsProvider('e1'));
    await pumpEventQueue();
    expect(repo.subscriptions, before + 1);
  });
}

class _Checkins implements BoatCheckinRepository {
  var subscriptions = 0;

  @override
  Stream<List<BoatCheckin>> watchCheckins(String eventId) {
    subscriptions++;
    return Stream.value(const []);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
