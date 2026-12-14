import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/core/app_config.dart';
import 'package:mpyc_raceday/core/clock.dart';
import 'package:mpyc_raceday/features/app_mode/application/mode_access.dart';
import 'package:mpyc_raceday/features/app_mode/data/app_mode.dart';
import 'package:mpyc_raceday/features/auth/data/auth_providers.dart';
import 'package:mpyc_raceday/features/auth/data/models/member.dart';
import 'package:mpyc_raceday/features/crew_assignment/domain/crew_assignment_repository.dart';
import 'package:mpyc_raceday/features/crew_assignment/presentation/crew_assignment_providers.dart';

final _today = DateTime(2026, 6, 13, 9);

MyAssignment _duty(DateTime date, ConfirmationStatus status) => MyAssignment(
  event: RaceEvent(
    id: 'e1',
    name: 'Saturday race',
    date: date,
    seriesId: 's',
    seriesName: 'Summer',
    status: EventStatus.scheduled,
  ),
  role: CrewRole.pro,
  status: status,
);

Member _member(List<MemberRole> roles) => Member(
  id: 'm1',
  firstName: 'Pat',
  lastName: 'Sailor',
  email: 'pat@example.com',
  mobileNumber: '',
  memberNumber: '1',
  membershipStatus: 'active',
  membershipCategory: 'full',
  memberTags: const [],
  clubspotId: '',
  roles: roles,
  lastSynced: _today,
  emergencyContact: const EmergencyContact(name: '', phone: ''),
);

void main() {
  test('Member alone gets only the race viewer', () {
    expect(allowedAppModes(roles: [MemberRole.member], onRcDutyToday: false), {
      AppMode.onshore,
    });
  });

  group('hasRcDutyOn', () {
    test('counts a pending or confirmed duty today', () {
      expect(
        hasRcDutyOn([_duty(_today, ConfirmationStatus.pending)], _today),
        isTrue,
      );
      expect(
        hasRcDutyOn([_duty(_today, ConfirmationStatus.confirmed)], _today),
        isTrue,
      );
    });

    test('ignores declined duty and other days', () {
      expect(
        hasRcDutyOn([_duty(_today, ConfirmationStatus.declined)], _today),
        isFalse,
      );
      expect(
        hasRcDutyOn([
          _duty(
            _today.add(const Duration(days: 1)),
            ConfirmationStatus.confirmed,
          ),
        ], _today),
        isFalse,
      );
    });
  });

  group('allowedAppModes', () {
    test('a member with no roles or duty only gets the race viewer', () {
      expect(allowedAppModes(roles: const [], onRcDutyToday: false), {
        AppMode.onshore,
      });
    });

    test('RC duty today unlocks race committee mode', () {
      expect(allowedAppModes(roles: const [], onRcDutyToday: true), {
        AppMode.raceCommittee,
        AppMode.onshore,
      });
    });

    test('RC chair always gets race committee mode', () {
      expect(
        allowedAppModes(
          roles: const [MemberRole.rcChair],
          onRcDutyToday: false,
        ),
        contains(AppMode.raceCommittee),
      );
    });

    test('skipper and crew roles unlock their modes, not RC', () {
      expect(
        allowedAppModes(
          roles: const [MemberRole.skipper],
          onRcDutyToday: false,
        ),
        {AppMode.skipper, AppMode.onshore},
      );
      expect(
        allowedAppModes(roles: const [MemberRole.crew], onRcDutyToday: false),
        {AppMode.crew, AppMode.onshore},
      );
    });

    test('admins get every mode', () {
      expect(
        allowedAppModes(
          roles: const [MemberRole.webAdmin],
          onRcDutyToday: false,
          raceInProgress: true,
        ),
        AppMode.values.toSet(),
      );
    });

    test('skippers and crew lose the race viewer while racing', () {
      expect(
        allowedAppModes(
          roles: const [MemberRole.skipper],
          onRcDutyToday: false,
          raceInProgress: true,
        ),
        {AppMode.skipper},
      );
      expect(
        allowedAppModes(
          roles: const [MemberRole.crew],
          onRcDutyToday: false,
          raceInProgress: true,
        ),
        {AppMode.crew},
      );
    });

    test('a skipper on RC duty keeps the viewer while racing', () {
      expect(
        allowedAppModes(
          roles: const [MemberRole.skipper],
          onRcDutyToday: true,
          raceInProgress: true,
        ),
        contains(AppMode.onshore),
      );
    });

    test('non-competitors keep the viewer while racing', () {
      expect(
        allowedAppModes(
          roles: const [],
          onRcDutyToday: false,
          raceInProgress: true,
        ),
        {AppMode.onshore},
      );
    });
  });

  group('resolveAppMode', () {
    test('keeps an allowed saved mode', () {
      expect(
        resolveAppMode(AppMode.skipper, {AppMode.skipper, AppMode.onshore}),
        AppMode.skipper,
      );
    });

    test('falls back to the race viewer', () {
      expect(
        resolveAppMode(AppMode.raceCommittee, {AppMode.onshore}),
        AppMode.onshore,
      );
    });

    test('falls back to the racing mode when the viewer is off', () {
      expect(resolveAppMode(AppMode.onshore, {AppMode.crew}), AppMode.crew);
    });

    test('keeps the saved mode while access is loading', () {
      expect(
        resolveAppMode(AppMode.raceCommittee, null),
        AppMode.raceCommittee,
      );
    });
  });

  group('modeForRoute', () {
    test('maps mode routes', () {
      expect(modeForRoute('/rc-home'), AppMode.raceCommittee);
      expect(modeForRoute('/timing/start/e1'), AppMode.raceCommittee);
      expect(modeForRoute('/rc-race/e1'), AppMode.raceCommittee);
      expect(modeForRoute('/skipper-checkin/e1'), AppMode.skipper);
      expect(modeForRoute('/crew-chat'), AppMode.crew);
      expect(modeForRoute('/onshore-live'), AppMode.onshore);
      expect(modeForRoute('/race-live-delayed/e1'), AppMode.onshore);
    });

    test('leaves shared routes open', () {
      expect(modeForRoute('/home'), isNull);
      expect(modeForRoute('/rules'), isNull);
      expect(modeForRoute('/mode-switcher'), isNull);
      expect(modeForRoute('/timingx'), isNull);
    });
  });

  group('providers', () {
    ProviderContainer container({
      required List<MemberRole> roles,
      List<MyAssignment> duties = const [],
      List<RaceDayStatus> races = const [],
    }) {
      final c = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(() => _today),
          currentUserProvider.overrideWith(
            (ref) => Stream.value(_member(roles)),
          ),
          dutyEventIdsProvider.overrideWith(
            (ref) => Stream.value({
              for (final duty in duties)
                if (duty.status != ConfirmationStatus.declined) duty.event.id,
            }),
          ),
          myAssignmentsProvider.overrideWith((ref) => Stream.value(duties)),
          todaysRacesProvider.overrideWith((ref) => Stream.value(races)),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    Future<void> settle(ProviderContainer c) async {
      c.listen(allowedAppModesProvider, (_, _) {});
      await c.read(currentUserProvider.future);
      if (AppConfig.useSupabase) {
        await c.read(dutyEventIdsProvider.future);
      } else {
        await c.read(myAssignmentsProvider.future);
      }
      await c.read(todaysRacesProvider.future);
    }

    test('member on RC duty today sees real-time positions', () async {
      final c = container(
        roles: const [],
        duties: [_duty(_today, ConfirmationStatus.confirmed)],
        races: const [RaceDayStatus(eventId: 'e1', status: 'setup')],
      );
      await settle(c);
      expect(c.read(allowedAppModesProvider), contains(AppMode.raceCommittee));
      expect(c.read(seesRealTimePositionsProvider), isTrue);
    });

    test('race viewer gets the delayed map', () async {
      final c = container(roles: const []);
      await settle(c);
      expect(c.read(seesRealTimePositionsProvider), isFalse);
      expect(c.read(effectiveAppModeProvider), AppMode.onshore);
    });

    test('crew is moved off the viewer once a race is running', () async {
      final c = container(
        roles: const [MemberRole.crew],
        races: const [RaceDayStatus(eventId: 'e1', status: 'running')],
      );
      await settle(c);
      expect(c.read(raceInProgressProvider), isTrue);
      expect(c.read(allowedAppModesProvider), {AppMode.crew});
      expect(c.read(effectiveAppModeProvider), AppMode.crew);
    });

    test('scoring is not racing', () async {
      final c = container(
        roles: const [MemberRole.crew],
        races: const [RaceDayStatus(eventId: 'e1', status: 'scoring')],
      );
      await settle(c);
      expect(c.read(raceInProgressProvider), isFalse);
      expect(c.read(allowedAppModesProvider), contains(AppMode.onshore));
    });

    test('access stays unknown until roles load, so a saved RC mode is kept', () async {
      final c = ProviderContainer(
        overrides: [
          clockProvider.overrideWithValue(() => _today),
          // Roles still loading (cold launch with a stored session).
          currentUserProvider.overrideWith((ref) => const Stream.empty()),
          dutyEventIdsProvider.overrideWith((ref) => Stream.value(const {})),
          myAssignmentsProvider.overrideWith((ref) => Stream.value(const [])),
          todaysRacesProvider.overrideWith((ref) => Stream.value(const [])),
        ],
      );
      addTearDown(c.dispose);
      c.listen(allowedAppModesProvider, (_, _) {});
      await c.read(todaysRacesProvider.future);
      expect(c.read(allowedAppModesProvider), isNull);
      expect(resolveAppMode(AppMode.raceCommittee, c.read(allowedAppModesProvider)),
          AppMode.raceCommittee);
    });
  });
}
