import 'package:raceday_domain/data.dart';

import 'mappers.dart';
import 'repositories_core.dart';
import 'rows.dart';

class SupabaseRaceEventRepository extends SupabaseRepo
    implements RaceEventRepository {
  SupabaseRaceEventRepository(super.db, {DateTime Function()? clock})
    : _now = clock ?? DateTime.now;
  final DateTime Function() _now;

  @override
  Stream<List<RaceEvent>> watchEvents(
    String clubId, {
    DateTime? from,
    DateTime? to,
  }) => streamWhere('race_events', 'club_id', clubId, orderBy: 'event_date')
      .map((rows) {
        final f = from == null
            ? null
            : DateTime(from.year, from.month, from.day);
        final t = to == null ? null : DateTime(to.year, to.month, to.day);
        return rows
            .map(raceEventFromRow)
            .where(
              (e) =>
                  (f == null || !e.eventDate.isBefore(f)) &&
                  (t == null || !e.eventDate.isAfter(t)),
            )
            .toList();
      });

  @override
  Stream<RaceEvent?> watchEvent(String eventId) => streamWhere(
    'race_events',
    'id',
    eventId,
  ).map((rows) => rows.map(raceEventFromRow).firstOrNull);

  @override
  Future<RaceEvent?> getEvent(String eventId) async {
    final r = await db
        .from('race_events')
        .select()
        .eq('id', eventId)
        .maybeSingle();
    return r == null ? null : raceEventFromRow(r);
  }

  /// "Today" uses the device's local date; clubs are local to their
  /// members, and the club timezone is applied server-side in Phase 7.
  @override
  Stream<List<RaceEvent>> watchTodaysEvents(String clubId) {
    final today = _now();
    return watchEvents(
      clubId,
      from: today,
      to: today,
    ).map((events) => events.where((e) => !isFyiOnly(e.name)).toList());
  }

  @override
  Future<String> saveEvent(RaceEvent event) {
    final row = raceEventToRow(event);
    if (!row.containsKey('id')) row['created_by'] = db.auth.currentUser?.id;
    return upsertReturningId('race_events', row);
  }

  @override
  Future<void> deleteEvent(String eventId) =>
      db.from('race_events').delete().eq('id', eventId);

  @override
  Future<void> updateSession(
    String eventId, {
    RaceSessionStatus? status,
    String? courseId,
    Map<String, FleetCourse>? fleetCourses,
    DateTime? startedAt,
    String? startMethod,
    bool? checkinsClosed,
    String? abandonedReason,
    bool? clubspotReady,
    String? vhfChannel,
  }) async {
    final now = iso(_now());
    final row = <String, dynamic>{
      if (status != null) 'session_status': status.wire,
      if (status == RaceSessionStatus.abandoned) 'abandoned_at': now,
      if (status == RaceSessionStatus.finalized) 'finalized_at': now,
      'course_id': ?courseId,
      if (courseId != null || fleetCourses != null) 'course_selected_at': now,
      if (fleetCourses != null) 'fleet_courses': fleetCoursesTo(fleetCourses),
      if (startedAt != null) 'started_at': iso(startedAt),
      'start_method': ?startMethod,
      'checkins_closed': ?checkinsClosed,
      'abandoned_reason': ?abandonedReason,
      'clubspot_ready': ?clubspotReady,
      'vhf_channel': ?vhfChannel,
    };
    if (row.isEmpty) return;
    await db.from('race_events').update(row).eq('id', eventId);
  }

  Future<void> _patch(String eventId, Row row) =>
      db.from('race_events').update(row).eq('id', eventId);

  @override
  Future<void> recordStart(
    String eventId, {
    required String raceStartId,
    required DateTime startedAt,
    required String method,
  }) => db
      .from('race_events')
      .update({
        'session_status': RaceSessionStatus.running.wire,
        'race_start_id': raceStartId,
        'started_at': iso(startedAt),
        'start_method': method,
      })
      .eq('id', eventId)
      // A start never reopens a race that was scored, finalized or abandoned.
      .inFilter('session_status', startableStatuses);

  /// Statuses a race can be started (or restarted) from.
  static final startableStatuses = [
    RaceSessionStatus.setup.wire,
    RaceSessionStatus.checkinOpen.wire,
    RaceSessionStatus.startPending.wire,
    RaceSessionStatus.running.wire,
  ];

  @override
  Future<void> clearStart(String eventId) => db
      .from('race_events')
      .update({
        'session_status': RaceSessionStatus.startPending.wire,
        'started_at': null,
        'start_method': null,
        'race_start_id': null,
      })
      .eq('id', eventId)
      .inFilter('session_status', [
        RaceSessionStatus.startPending.wire,
        RaceSessionStatus.running.wire,
      ]);

  @override
  Future<void> finalizeSession(String eventId, {String? notes}) =>
      _patch(eventId, {
        'session_status': RaceSessionStatus.finalized.wire,
        'finalized_at': iso(_now()),
        'clubspot_ready': true,
        'notes': ?notes,
      });

  @override
  Future<void> unAbandonSession(
    String eventId, {
    RaceSessionStatus restoreTo = RaceSessionStatus.scoring,
  }) => _patch(eventId, {
    'session_status': restoreTo.wire,
    'abandoned_at': null,
    'abandoned_reason': null,
  });

  /// One transaction on the server (reset_race_event), so a reset never
  /// leaves half a race behind.
  @override
  Future<void> resetSession(String eventId, {bool clearCheckins = false}) =>
      db.rpc(
        'reset_race_event',
        params: {'p_event': eventId, 'p_clear_checkins': clearCheckins},
      );

  @override
  Stream<List<CrewSlot>> watchCrewSlots(String eventId) => streamWhere(
    'event_crew_slots',
    'event_id',
    eventId,
    orderBy: 'sort_order',
  ).map((rows) => rows.map(crewSlotFromRow).toList());

  @override
  Stream<List<CrewSlot>> watchClubCrewSlots(String clubId) => streamWhere(
    'event_crew_slots',
    'club_id',
    clubId,
    orderBy: 'sort_order',
  ).map((rows) => rows.map(crewSlotFromRow).toList());

  /// Replaces the event's roster with [slots] (in order).
  @override
  Future<void> saveCrewSlots(
    String clubId,
    String eventId,
    List<CrewSlot> slots,
  ) async {
    final keep = slots.map((s) => s.id).where((id) => id.isNotEmpty).toList();
    var del = db.from('event_crew_slots').delete().eq('event_id', eventId);
    if (keep.isNotEmpty) del = del.not('id', 'in', '(${keep.join(',')})');
    await del;
    if (slots.isEmpty) return;
    final rows = [
      for (var i = 0; i < slots.length; i++)
        crewSlotToRow(clubId, eventId, slots[i], i),
    ];
    final existing = rows.where((r) => r.containsKey('id')).toList();
    final fresh = rows.where((r) => !r.containsKey('id')).toList();
    if (existing.isNotEmpty) await db.from('event_crew_slots').upsert(existing);
    if (fresh.isNotEmpty) await db.from('event_crew_slots').insert(fresh);
  }

  @override
  Future<void> respondToCrewSlot(
    String slotId,
    ConfirmationStatus status, {
    String? declineReason,
  }) async {
    await db.rpc(
      'respond_to_crew_slot',
      params: {
        'p_slot': slotId,
        'p_status': status.name,
        'p_decline_reason': declineReason,
      },
    );
  }

  @override
  Stream<List<CrewSlot>> watchMySlots(String clubId) async* {
    final me = await db
        .from('members')
        .select('id')
        .eq('club_id', clubId)
        .eq('user_id', uid)
        .maybeSingle();
    if (me == null) {
      yield const [];
      return;
    }
    yield* streamWhere(
      'event_crew_slots',
      'member_id',
      me['id'] as String,
    ).map((rows) => rows.map(crewSlotFromRow).toList());
  }

  @override
  Stream<List<SeasonSeries>> watchSeries(String clubId) => streamWhere(
    'season_series',
    'club_id',
    clubId,
    orderBy: 'start_date',
  ).map((rows) => rows.map(seriesFromRow).toList());

  @override
  Future<String> saveSeries(SeasonSeries series) =>
      upsertReturningId('season_series', seriesToRow(series));

  @override
  Future<void> deleteSeries(String seriesId) =>
      db.from('season_series').delete().eq('id', seriesId);

  @override
  Stream<List<BoatCrewAssignment>> watchBoatCrew(
    String clubId, {
    String? eventId,
    String? boatId,
  }) {
    final Stream<List<Row>> base = eventId != null
        ? streamWhere('boat_crew_assignments', 'event_id', eventId)
        : boatId != null
        ? streamWhere('boat_crew_assignments', 'boat_id', boatId)
        : streamWhere('boat_crew_assignments', 'club_id', clubId);
    return base.map(
      (rows) => rows
          .map(boatCrewFromRow)
          .where(
            (a) => a.clubId == clubId && (boatId == null || a.boatId == boatId),
          )
          .toList(),
    );
  }

  @override
  Stream<List<BoatCrewAssignment>> watchMyBoatCrewAssignments(String clubId) =>
      streamWhere('boat_crew_assignments', 'crew_user_id', uid).map(
        (rows) =>
            rows.map(boatCrewFromRow).where((a) => a.clubId == clubId).toList(),
      );

  @override
  Future<String> saveBoatCrewAssignment(BoatCrewAssignment a) {
    final row = boatCrewToRow(a);
    if (!row.containsKey('id')) row['assigned_by'] = db.auth.currentUser?.id;
    return upsertReturningId('boat_crew_assignments', row);
  }

  @override
  Future<void> deleteBoatCrewAssignment(String assignmentId) =>
      db.from('boat_crew_assignments').delete().eq('id', assignmentId);

  @override
  Future<void> respondToBoatCrewAssignment(
    String assignmentId,
    ConfirmationStatus status,
  ) async {
    await db.rpc(
      'respond_to_boat_crew_assignment',
      params: {'p_assignment': assignmentId, 'p_status': status.name},
    );
  }

  @override
  Future<void> signOffCrew(
    String clubId, {
    String? eventId,
    String? boatId,
  }) async {
    await db.from('crew_signoffs').insert({
      'club_id': clubId,
      'event_id': ?eventId,
      'boat_id': ?boatId,
      'user_id': uid,
    });
  }
}

class SupabaseRaceStartRepository extends SupabaseRepo
    implements RaceStartRepository {
  SupabaseRaceStartRepository(super.db);

  @override
  Stream<List<RaceStart>> watchStarts(String eventId) => streamWhere(
    'race_starts',
    'event_id',
    eventId,
    orderBy: 'race_number',
  ).map((rows) => rows.map(raceStartFromRow).toList());

  @override
  Stream<RaceStart?> watchStart(String startId) => streamWhere(
    'race_starts',
    'id',
    startId,
  ).map((rows) => rows.isEmpty ? null : raceStartFromRow(rows.first));

  @override
  Future<String> saveStart(RaceStart start) =>
      upsertReturningId('race_starts', raceStartToRow(start));

  @override
  Future<void> deleteStart(String startId) =>
      db.from('race_starts').delete().eq('id', startId);
}

class SupabaseCheckinRepository extends SupabaseRepo
    implements CheckinRepository {
  SupabaseCheckinRepository(super.db);

  @override
  Stream<List<BoatCheckin>> watchCheckins(String eventId) => streamWhere(
    'boat_checkins',
    'event_id',
    eventId,
    orderBy: 'sail_number',
  ).map((rows) => rows.map(checkinFromRow).toList());

  @override
  Future<String> saveCheckin(BoatCheckin checkin) {
    final row = checkinToRow(checkin)..remove('id');
    row['checked_in_by'] ??= db.auth.currentUser?.id;
    return upsertReturningId(
      'boat_checkins',
      row,
      onConflict: 'event_id,sail_number',
    );
  }

  @override
  Future<void> updateStatus(
    String checkinId,
    CheckinStatus status, {
    DateTime? finishedAt,
  }) async {
    await db
        .from('boat_checkins')
        .update({
          'status': status.wire,
          if (finishedAt != null) 'finished_at': iso(finishedAt),
        })
        .eq('id', checkinId);
  }

  @override
  Future<void> deleteCheckin(String checkinId) =>
      db.from('boat_checkins').delete().eq('id', checkinId);
}

class SupabaseFinishRecordRepository extends SupabaseRepo
    implements FinishRecordRepository {
  SupabaseFinishRecordRepository(super.db);

  @override
  Stream<List<FinishRecord>> watchFinishes(
    String eventId, {
    String? raceStartId,
  }) => streamWhere('finish_records', 'event_id', eventId, orderBy: 'position')
      .map(
        (rows) => rows
            .map(finishFromRow)
            .where((f) => raceStartId == null || f.raceStartId == raceStartId)
            .toList(),
      );

  @override
  Stream<List<FinishRecord>> watchFinishesForStart(String raceStartId) =>
      streamWhere(
        'finish_records',
        'race_start_id',
        raceStartId,
        orderBy: 'position',
      ).map((rows) => rows.map(finishFromRow).toList());

  @override
  Future<String> saveFinish(FinishRecord record) => upsertReturningId(
    'finish_records',
    finishToRow(record, recordedBy: db.auth.currentUser?.id),
  );

  @override
  Future<void> saveAll(List<FinishRecord> records) async {
    final me = db.auth.currentUser?.id;
    final rows = records.map((r) => finishToRow(r, recordedBy: me)).toList();
    final existing = rows.where((r) => r.containsKey('id')).toList();
    final fresh = rows.where((r) => !r.containsKey('id')).toList();
    if (existing.isNotEmpty) await db.from('finish_records').upsert(existing);
    if (fresh.isNotEmpty) await db.from('finish_records').insert(fresh);
  }

  @override
  Future<void> deleteFinish(String finishId) =>
      db.from('finish_records').delete().eq('id', finishId);
}
