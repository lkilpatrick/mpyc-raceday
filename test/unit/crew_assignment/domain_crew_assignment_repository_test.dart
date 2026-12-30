import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/crew_assignment/data/crew_assignment_repository_domain.dart';
import 'package:mpyc_raceday/features/crew_assignment/data/crew_calendar_csv.dart';
import 'package:mpyc_raceday/features/crew_assignment/domain/crew_assignment_repository.dart';
import 'package:raceday_domain/data.dart' as d;

const _club = 'club-1';
const _e1 = '11111111-1111-4111-8111-111111111111';
const _s1 = '22222222-2222-4222-8222-222222222222';
const _m1 = '33333333-3333-4333-8333-333333333333';

class _Events implements d.RaceEventRepository {
  final events = <String, d.RaceEvent>{};
  final slots = <d.CrewSlot>[];
  final series = <d.SeasonSeries>[];
  final responses = <(String, d.ConfirmationStatus, String?)>[];
  var _n = 0;

  String _id() =>
      '00000000-0000-4000-8000-${(++_n).toString().padLeft(12, '0')}';

  @override
  Stream<List<d.RaceEvent>> watchEvents(
    String clubId, {
    DateTime? from,
    DateTime? to,
  }) => Stream.value(events.values.toList());

  @override
  Stream<d.RaceEvent?> watchEvent(String id) => Stream.value(events[id]);

  @override
  Future<d.RaceEvent?> getEvent(String id) async => events[id];

  @override
  Future<String> saveEvent(d.RaceEvent e) async {
    final id = e.id.isEmpty ? _id() : e.id;
    events[id] =
        d.RaceEvent(
          id: id,
          clubId: e.clubId,
          name: e.name,
          eventDate: e.eventDate,
        ).copyWith(
          seriesId: e.seriesId,
          startTime: e.startTime,
          status: e.status,
          notes: e.notes,
          sessionStatus: e.sessionStatus,
          description: e.description,
        );
    return id;
  }

  @override
  Stream<List<d.CrewSlot>> watchCrewSlots(String eventId) =>
      Stream.value(slots.where((s) => s.eventId == eventId).toList());

  @override
  Stream<List<d.CrewSlot>> watchClubCrewSlots(String clubId) =>
      Stream.value(List.of(slots));

  @override
  Stream<List<d.CrewSlot>> watchMySlots(String clubId) =>
      Stream.value(slots.where((s) => s.memberId == _m1).toList());

  @override
  Future<void> saveCrewSlots(
    String clubId,
    String eventId,
    List<d.CrewSlot> list,
  ) async {
    slots
      ..removeWhere((s) => s.eventId == eventId)
      ..addAll([
        for (final s in list)
          d.CrewSlot(
            id: s.id.isEmpty ? _id() : s.id,
            eventId: eventId,
            role: s.role,
            memberId: s.memberId,
            memberName: s.memberName,
            status: s.status,
            confirmedAt: s.confirmedAt,
            sortOrder: s.sortOrder,
          ),
      ]);
  }

  @override
  Future<void> respondToCrewSlot(
    String slotId,
    d.ConfirmationStatus status, {
    String? declineReason,
  }) async => responses.add((slotId, status, declineReason));

  @override
  Stream<List<d.SeasonSeries>> watchSeries(String clubId) =>
      Stream.value(List.of(series));

  @override
  Future<String> saveSeries(d.SeasonSeries s) async {
    final id = s.id.isEmpty ? _id() : s.id;
    series
      ..removeWhere((x) => x.id == id)
      ..add(
        d.SeasonSeries(
          id: id,
          clubId: s.clubId,
          code: s.code,
          name: s.name,
          startDate: s.startDate,
          endDate: s.endDate,
          dayOfWeek: s.dayOfWeek,
          color: s.color,
        ),
      );
    return id;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Members implements d.MemberRepository {
  final roster = [
    const d.Member(
      id: _m1,
      clubId: _club,
      firstName: 'Pat',
      lastName: 'Lee',
      memberTags: ['rc_qualified'],
    ),
  ];

  @override
  Stream<List<d.Member>> watchMembers(
    String clubId, {
    bool activeOnly = false,
  }) => Stream.value(roster);

  @override
  Stream<d.Member?> watchMyMember(String clubId) => Stream.value(roster.first);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late _Events events;
  late _Members members;
  late DomainCrewAssignmentRepository repo;

  setUp(() {
    events = _Events();
    members = _Members();
    repo = DomainCrewAssignmentRepository(
      clubId: _club,
      events: events,
      members: members,
    );
  });

  test('joins slots and series names into events', () async {
    events.series.add(
      const d.SeasonSeries(
        id: _s1,
        clubId: _club,
        code: 'sunset',
        name: 'Sunset',
      ),
    );
    events.events[_e1] = d.RaceEvent(
      id: _e1,
      clubId: _club,
      name: 'Race 1',
      eventDate: DateTime(2026, 6, 3),
      seriesId: _s1,
      startTime: 18 * 60 + 30,
    );
    events.slots.addAll([
      const d.CrewSlot(
        id: 'b',
        eventId: _e1,
        role: d.CrewRole.finishBoat,
        sortOrder: 1,
      ),
      const d.CrewSlot(
        id: 'a',
        eventId: _e1,
        role: d.CrewRole.pro,
        memberId: _m1,
        memberName: 'Pat Lee',
        status: d.ConfirmationStatus.confirmed,
      ),
    ]);

    final list = await repo.watchUpcomingEvents().first;
    final e = list.single;
    expect(e.seriesName, 'Sunset');
    expect(e.startTime, const TimeOfDay(hour: 18, minute: 30));
    expect(e.crewSlots.map((s) => s.role), [CrewRole.pro, CrewRole.markBoat]);
    expect(e.confirmedCount, 1);
  });

  test('saving keeps slot ids, finer roles and resolves names', () async {
    events.events[_e1] = d.RaceEvent(
      id: _e1,
      clubId: _club,
      name: 'Race 1',
      eventDate: DateTime(2026, 6, 3),
      sessionStatus: d.RaceSessionStatus.running,
    );
    events.slots.add(
      const d.CrewSlot(id: 'slot-a', eventId: _e1, role: d.CrewRole.finishBoat),
    );

    await repo.updateCrewSlots(_e1, const [
      CrewSlot(
        role: CrewRole.markBoat,
        memberId: 'user_123',
        memberName: 'Pat Lee',
      ),
      CrewSlot(role: CrewRole.safetyBoat, memberName: 'Guest'),
    ]);

    expect(events.slots[0].id, 'slot-a');
    expect(events.slots[0].role, d.CrewRole.finishBoat);
    expect(events.slots[0].memberId, _m1);
    expect(events.slots[1].memberId, isNull);
    expect(events.slots[1].role, d.CrewRole.safetyBoat);

    final app = (await repo.watchUpcomingEvents().first).single;
    await repo.saveEvent(app.copyWith(notes: 'Bring flags'));
    expect(events.events[_e1]!.notes, 'Bring flags');
    expect(
      events.events[_e1]!.sessionStatus,
      d.RaceSessionStatus.running,
      reason: 'race-day fields survive a calendar edit',
    );
  });

  test('new events with legacy series ids create the series once', () async {
    final event = RaceEvent(
      id: 'import_1',
      name: 'Sunset Series #1',
      date: DateTime(2026, 6, 3),
      seriesId: 'sunset_series',
      seriesName: 'Sunset Series',
      status: EventStatus.scheduled,
    );
    await repo.saveEvent(event);
    await repo.saveEvent(event.copyWith(name: 'Sunset Series #2'));
    expect(events.series, hasLength(1));
    expect(events.series.single.code, 'sunset_series');
    expect(events.events.values.map((e) => e.seriesId).toSet(), {
      events.series.single.id,
    });
  });

  test('my assignments and confirmation use my roster slot', () async {
    final soon = DateTime.now().add(const Duration(days: 3));
    events.events[_e1] = d.RaceEvent(
      id: _e1,
      clubId: _club,
      name: 'Race 1',
      eventDate: soon,
    );
    events.slots.addAll([
      const d.CrewSlot(id: 'other', eventId: _e1, role: d.CrewRole.pro),
      const d.CrewSlot(
        id: 'mine',
        eventId: _e1,
        role: d.CrewRole.pro,
        memberId: _m1,
        sortOrder: 1,
      ),
    ]);

    final mine = await repo.watchMyAssignments('ignored').first;
    expect(mine.single.role, CrewRole.pro);

    await repo.updateConfirmation(
      _e1,
      CrewRole.pro,
      ConfirmationStatus.declined,
      reason: 'Away',
    );
    expect(events.responses.single, (
      'mine',
      d.ConfirmationStatus.declined,
      'Away',
    ));
  });

  test(
    'import creates new events with default slots and updates dupes',
    () async {
      final rows = [
        {'Title': 'JANUARY', 'Start Date': ''},
        {
          'Title': 'Sunset Series #1',
          'Start Date': 'Wednesday, June 3, 2026',
          'Start Time': '6:00 PM',
        },
        {'Title': 'Bad', 'Start Date': 'someday'},
      ];
      final first = await repo.importCalendar(rows);
      expect((first.created, first.updated, first.skipped), (1, 0, 2));
      expect(first.errors.single, contains('Bad'));
      expect(events.slots, hasLength(4));

      final again = await repo.importCalendar(rows);
      expect((again.created, again.updated), (0, 1));
      expect(events.events, hasLength(1));
      expect(events.events.values.single.startTime, 18 * 60);
    },
  );

  test(
    'a revision can explicitly retract a start time without erasing history',
    () async {
      final row = {'Title': 'Club race', 'Start Date': '2027-07-18'};
      Future<void> importTime(String? time) async {
        await repo.importCalendar([
          {...row, 'Start Time': ?time},
        ]);
      }

      await importTime('2:00 PM');
      await importTime(null);
      expect(events.events.values.single.startTime, 14 * 60);
      await importTime('TBD');
      expect(events.events.values.single.startTime, isNull);
      await importTime('12:30 PM');
      final race = events.events.values.single;
      events.events[race.id] = race.copyWith(status: d.EventStatus.completed);
      await importTime('NA');
      expect(events.events.values.single.startTime, 12 * 60 + 30);
      expect(events.slots, hasLength(4));
    },
  );

  test(
    'FYI days have no duty slots and reimport preserves race history',
    () async {
      final rows = [
        {
          'Title': 'Guest weekend (FYI only)',
          'Start Date': 'Saturday/Sunday, July 17 & 18, 2027',
        },
        {'Title': 'Club race', 'Start Date': 'Sunday, July 18, 2027'},
      ];
      final first = await repo.importCalendar([...rows, rows.last]);
      expect((first.created, first.skipped), (3, 1));
      expect(first.errors.single, contains('Duplicate row'));
      final race = events.events.values.singleWhere(
        (e) => e.name == 'Club race',
      );
      expect(events.slots, hasLength(4));
      expect(events.slots.every((s) => s.eventId == race.id), isTrue);
      events.events[race.id] = race.copyWith(
        status: d.EventStatus.completed,
        sessionStatus: d.RaceSessionStatus.finalized,
        notes: 'Final',
      );
      final again = await repo.importCalendar(rows);
      expect((again.created, again.updated, again.errors.length), (0, 3, 0));
      expect(events.slots, hasLength(4));
      expect(events.events[race.id]!.status, d.EventStatus.completed);
      expect(
        events.events[race.id]!.sessionStatus,
        d.RaceSessionStatus.finalized,
      );
      expect(events.events[race.id]!.notes, 'Final');
    },
  );

  test('series colour and weekday round trip', () async {
    await repo.saveSeries(
      SeriesDefinition(
        id: 'new',
        name: 'Sunset',
        color: const Color(0xFF123456),
        startDate: DateTime(2026, 6, 1),
        endDate: DateTime(2026, 6, 30),
        recurringWeekday: DateTime.wednesday,
      ),
    );
    expect(events.series.single.color, '#123456');
    final s = (await repo.watchSeries().first).single;
    expect(s.color, const Color(0xFF123456));

    await repo.generateSeriesEvents(s.id);
    expect(events.events, hasLength(4)); // Wednesdays in June 2026
    expect(events.slots, hasLength(16));
  });

  test('fair suggestions favour members with fewer duties', () async {
    events.slots.addAll([
      const d.CrewSlot(
        id: 'x',
        eventId: _e1,
        role: d.CrewRole.pro,
        memberName: 'Busy',
      ),
      const d.CrewSlot(
        id: 'y',
        eventId: _e1,
        role: d.CrewRole.pro,
        memberName: 'Busy',
      ),
    ]);
    expect(await repo.suggestFairAssignments(_e1), ['Pat Lee', 'Busy']);
  });

  group('Auto-assign uses real roster members', () {
    const m2 = '77777777-7777-4777-8777-777777777777';
    const m3 = '55555555-5555-4555-8555-555555555555';
    const m4 = '66666666-6666-4666-8666-666666666666';

    setUp(() {
      members.roster.addAll(const [
        d.Member(
          id: m2,
          clubId: _club,
          firstName: 'Sam',
          lastName: 'Ortiz',
          memberTags: ['rc_qualified'],
        ),
        d.Member(id: m3, clubId: _club, firstName: 'Kim', lastName: 'Ng'),
        d.Member(id: m4, clubId: _club, firstName: 'Kim', lastName: 'Ng'),
      ]);
    });

    test('candidates carry roster ids, fairest first', () async {
      events.slots.addAll(const [
        d.CrewSlot(
          id: 'a',
          eventId: _e1,
          role: d.CrewRole.pro,
          memberId: _m1,
          memberName: 'Pat Lee',
        ),
        // Name-only slot that matches two members: not counted for either.
        d.CrewSlot(
          id: 'b',
          eventId: _e1,
          role: d.CrewRole.pro,
          memberName: 'Kim Ng',
        ),
        // A name that is not on the roster at all is never offered.
        d.CrewSlot(
          id: 'c',
          eventId: _e1,
          role: d.CrewRole.pro,
          memberName: 'Alex PRO',
        ),
      ]);
      final list = await repo.crewCandidates(_e1);
      expect(
        [for (final c in list) (c.name, c.duties, c.eligible)],
        [
          ('Sam Ortiz', 0, true),
          ('Pat Lee', 1, true),
          ('Kim Ng', 0, false),
          ('Kim Ng', 0, false),
        ],
      );
      expect(list.first.memberId, m2);
      expect(list.map((c) => c.name), isNot(contains('Alex PRO')));
    });

    test('fairCrewSlots gives each slot a different real member', () async {
      final slots = [
        const CrewSlot(role: CrewRole.pro),
        const CrewSlot(role: CrewRole.signalBoat),
        const CrewSlot(role: CrewRole.markBoat),
      ];
      final filled = fairCrewSlots(slots, await repo.crewCandidates(_e1));
      // Only the two eligible members are used; the third slot is left
      // empty rather than given a made-up name.
      expect([for (final s in filled) s.memberId], [_m1, m2, null]);
      expect(filled.last.memberName, isNull);
      expect(
        filled.every((s) => s.status == ConfirmationStatus.pending),
        isTrue,
      );
    });

    test('with nobody eligible, any active member can be picked', () {
      final filled = fairCrewSlots(
        [const CrewSlot(role: CrewRole.pro)],
        const [CrewCandidate(memberId: m3, name: 'Kim Ng')],
      );
      expect(filled.single.memberId, m3);
    });

    test('a member kept in the same slot keeps their confirmation', () {
      final filled = fairCrewSlots(
        [
          const CrewSlot(
            role: CrewRole.pro,
            memberId: m2,
            memberName: 'Sam Ortiz',
            status: ConfirmationStatus.confirmed,
          ),
        ],
        const [CrewCandidate(memberId: m2, name: 'Sam Ortiz', eligible: true)],
      );
      expect(filled.single.status, ConfirmationStatus.confirmed);
    });
  });

  test('csv rows round trip', () {
    final parsed = CrewCalendarCsv.parseRow({
      'Title': 'Commodore Cup',
      'Start Date': 'Saturday, June 6,2026',
      'Start Time': '12:00 PM',
    });
    final event = (parsed as CsvEvent).event;
    expect(event.seriesName, 'Commodores Regatta');
    expect(
      CrewCalendarCsv.toRow(event)['Start Date'],
      'Saturday, June 06, 2026',
    );
    expect(CrewCalendarCsv.toRow(event)['Start Time'], '12:00 PM');
  });
}
