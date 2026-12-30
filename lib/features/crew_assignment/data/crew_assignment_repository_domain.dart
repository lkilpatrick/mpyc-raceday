import 'dart:async';

import 'package:flutter/material.dart';
import 'package:raceday_domain/data.dart' as d;

import '../domain/crew_assignment_repository.dart';
import 'crew_calendar_csv.dart';

/// [CrewAssignmentRepository] over the backend-neutral domain repositories
/// (Supabase). Events, RC duty slots and series live in their own tables;
/// this joins them back into the app's event-with-slots shape.
class DomainCrewAssignmentRepository implements CrewAssignmentRepository {
  DomainCrewAssignmentRepository({
    required this.clubId,
    required this.events,
    required this.members,
    this.incidents,
    this.checklists,
    this.weather,
    this.functions,
  });

  final String clubId;
  final d.RaceEventRepository events;
  final d.MemberRepository members;
  final d.IncidentRepository? incidents;
  final d.ChecklistRepository? checklists;
  final d.WeatherRepository? weather;
  final d.FunctionsClient? functions;

  static final _uuid = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
    caseSensitive: false,
  );
  static bool isUuid(String? id) => id != null && _uuid.hasMatch(id);

  static const defaultSlots = [
    CrewSlot(role: CrewRole.pro),
    CrewSlot(role: CrewRole.signalBoat),
    CrewSlot(role: CrewRole.markBoat),
    CrewSlot(role: CrewRole.safetyBoat),
  ];

  // ── Mapping ──

  static CrewRole roleFromDomain(d.CrewRole r) => switch (r) {
    d.CrewRole.pro || d.CrewRole.assistantPro => CrewRole.pro,
    d.CrewRole.signalBoat => CrewRole.signalBoat,
    d.CrewRole.markBoat || d.CrewRole.finishBoat => CrewRole.markBoat,
    d.CrewRole.safetyBoat || d.CrewRole.other => CrewRole.safetyBoat,
  };

  static d.CrewRole roleToDomain(CrewRole r) =>
      d.CrewRole.values.byName(r.name);

  static ConfirmationStatus confirmFromDomain(d.ConfirmationStatus s) =>
      ConfirmationStatus.values.byName(s.name);
  static d.ConfirmationStatus confirmToDomain(ConfirmationStatus s) =>
      d.ConfirmationStatus.values.byName(s.name);

  static EventStatus statusFromDomain(d.EventStatus s) => switch (s) {
    d.EventStatus.cancelled => EventStatus.cancelled,
    d.EventStatus.completed => EventStatus.completed,
    _ => EventStatus.scheduled,
  };

  static TimeOfDay? timeFromMinutes(int? m) =>
      m == null ? null : TimeOfDay(hour: m ~/ 60, minute: m % 60);
  static int? minutesFromTime(TimeOfDay? t) =>
      t == null ? null : t.hour * 60 + t.minute;

  static Color colorFromHex(String hex) {
    final v = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
    if (v == null) return Colors.blue;
    return Color(hex.length <= 7 ? 0xFF000000 | v : v);
  }

  static String colorToHex(Color c) =>
      '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

  static CrewSlot slotFromDomain(d.CrewSlot s) => CrewSlot(
    role: roleFromDomain(s.role),
    memberId: s.memberId,
    memberName: s.memberName,
    status: confirmFromDomain(s.status),
  );

  static RaceEvent eventFromDomain(
    d.RaceEvent e, {
    List<d.CrewSlot> slots = const [],
    Map<String, d.SeasonSeries> series = const {},
  }) {
    final s = e.seriesId == null ? null : series[e.seriesId];
    final sorted = [...slots]
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    return RaceEvent(
      id: e.id,
      name: e.name,
      date: e.eventDate,
      seriesId: e.seriesId ?? '',
      seriesName: s?.name ?? '',
      status: statusFromDomain(e.status),
      startTime: timeFromMinutes(e.startTime),
      notes: e.notes,
      crewSlots: sorted.map(slotFromDomain).toList(),
      description: e.description,
      location: e.location,
      contact: e.contact,
      extraInfo: e.extraInfo,
      rcFleet: e.rcFleet,
      raceCommittee: e.raceCommittee,
    );
  }

  static SeriesDefinition seriesFromDomain(d.SeasonSeries s) {
    final now = DateTime.now();
    return SeriesDefinition(
      id: s.id,
      name: s.name,
      color: colorFromHex(s.color),
      startDate: s.startDate ?? DateTime(now.year),
      endDate: s.endDate ?? DateTime(now.year, 12, 31),
      recurringWeekday: s.dayOfWeek,
    );
  }

  static String seriesCode(String name) =>
      name.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');

  // ── Streams ──

  Stream<Map<String, d.SeasonSeries>> get _seriesById =>
      events.watchSeries(clubId).map((list) => {for (final s in list) s.id: s});

  @override
  Stream<List<RaceEvent>> watchUpcomingEvents() => _combine3(
    events.watchEvents(clubId),
    events.watchClubCrewSlots(clubId),
    _seriesById,
    (evts, slots, series) {
      final byEvent = <String, List<d.CrewSlot>>{};
      for (final s in slots) {
        (byEvent[s.eventId] ??= []).add(s);
      }
      return [
        for (final e in evts)
          eventFromDomain(e, slots: byEvent[e.id] ?? const [], series: series),
      ];
    },
  );

  /// [userId] is ignored: the backend knows the signed-in user and links
  /// them to their roster entry.
  @override
  Stream<List<MyAssignment>> watchMyAssignments(String userId) => _combine3(
    events.watchMySlots(clubId),
    watchUpcomingEvents(),
    Stream.value(null),
    (mine, upcoming, _) {
      final cutoff = DateTime.now().subtract(const Duration(days: 1));
      final byId = {for (final e in upcoming) e.id: e};
      return [
        for (final slot in mine)
          if (byId[slot.eventId] case final event?)
            if (event.date.isAfter(cutoff))
              MyAssignment(
                event: event,
                role: roleFromDomain(slot.role),
                status: confirmFromDomain(slot.status),
              ),
      ];
    },
  );

  @override
  Stream<EventDetailData> watchEventDetail(String eventId) =>
      _combine3(
        events.watchEvent(eventId),
        events.watchCrewSlots(eventId),
        _seriesById,
        (e, slots, series) => (e, slots, series),
      ).asyncMap((t) async {
        final (e, slots, series) = t;
        if (e == null) {
          return EventDetailData(
            event: RaceEvent(
              id: eventId,
              name: 'Not found',
              date: DateTime.now(),
              seriesId: '',
              seriesName: '',
              status: EventStatus.scheduled,
            ),
          );
        }
        return EventDetailData(
          event: eventFromDomain(e, slots: slots, series: series),
          weatherSummary: await _weatherSummary(eventId),
          incidentCount: await _count(
            incidents?.watchIncidents(clubId, eventId: eventId),
          ),
          completedChecklists: await _count(
            checklists?.watchCompletions(clubId, eventId: eventId),
          ),
        );
      });

  Future<String?> _weatherSummary(String eventId) async {
    final w = weather;
    if (w == null) return null;
    try {
      final entries = await w.watchEntries(clubId, eventId: eventId).first;
      if (entries.isEmpty) return null;
      final last = entries.last;
      return '${last.windSpeedKts?.round() ?? '?'}kt, ${last.seaState ?? '?'}';
    } catch (_) {
      return null;
    }
  }

  static Future<int> _count(Stream<List<Object?>>? s) async {
    if (s == null) return 0;
    try {
      return (await s.first).length;
    } catch (_) {
      return 0;
    }
  }

  @override
  Stream<List<SeriesDefinition>> watchSeries() => events
      .watchSeries(clubId)
      .map((list) => list.map(seriesFromDomain).toList());

  // ── Writes ──

  @override
  Future<void> saveEvent(RaceEvent event) async {
    final id = await _saveEventRow(event);
    await _saveSlots(id, event.crewSlots);
  }

  /// Upserts the event row, keeping race-day session fields. Ids that are
  /// not uuids (imports, generated series dates) create a new row.
  Future<String> _saveEventRow(
    RaceEvent event, {
    String? seriesId,
    bool clearStartTime = false,
  }) async {
    final existing = isUuid(event.id) ? await events.getEvent(event.id) : null;
    final resolvedSeries = seriesId ?? await _resolveSeries(event);
    final status = switch (event.status) {
      EventStatus.cancelled => d.EventStatus.cancelled,
      EventStatus.completed => d.EventStatus.completed,
      EventStatus.scheduled =>
        existing?.status == d.EventStatus.active
            ? d.EventStatus.active
            : d.EventStatus.scheduled,
    };
    final base =
        existing ??
        d.RaceEvent(
          id: '',
          clubId: clubId,
          name: event.name,
          eventDate: event.date,
        );
    return events.saveEvent(
      base.copyWith(
        name: event.name,
        eventDate: event.date,
        seriesId: resolvedSeries,
        startTime: minutesFromTime(event.startTime),
        clearStartTime: clearStartTime && status == d.EventStatus.scheduled,
        status: status,
        description: event.description,
        location: event.location,
        contact: event.contact,
        extraInfo: event.extraInfo,
        rcFleet: event.rcFleet,
        raceCommittee: event.raceCommittee,
        notes: event.notes,
      ),
    );
  }

  /// Series ids from the old app are names or codes ("sunset_series"); find
  /// the matching series row, creating it if needed.
  Future<String?> _resolveSeries(RaceEvent event) async {
    if (event.seriesId.isEmpty && event.seriesName.isEmpty) return null;
    if (isUuid(event.seriesId)) return event.seriesId;
    final code = seriesCode(
      event.seriesId.isNotEmpty ? event.seriesId : event.seriesName,
    );
    final all = await events.watchSeries(clubId).first;
    for (final s in all) {
      if (s.code == code || seriesCode(s.name) == code) return s.id;
    }
    final name = event.seriesName.isNotEmpty
        ? event.seriesName
        : event.seriesId.replaceAll('_', ' ');
    return events.saveSeries(
      d.SeasonSeries(id: '', clubId: clubId, code: code, name: name),
    );
  }

  Future<void> _saveSlots(String eventId, List<CrewSlot> slots) async {
    final existing = isUuid(eventId)
        ? ([...await events.watchCrewSlots(eventId).first]
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
        : <d.CrewSlot>[];
    final roster = await _roster();
    final out = <d.CrewSlot>[];
    for (var i = 0; i < slots.length; i++) {
      final s = slots[i];
      final prev = i < existing.length ? existing[i] : null;
      final memberId = _resolveMember(s, roster);
      final sameMember = prev != null && prev.memberId == memberId;
      out.add(
        d.CrewSlot(
          id: prev?.id ?? '',
          eventId: eventId,
          // Keep finer-grained roles (assistant PRO, finish boat) the app
          // can't show, as long as the app didn't change them.
          role: prev != null && roleFromDomain(prev.role) == s.role
              ? prev.role
              : roleToDomain(s.role),
          memberId: memberId,
          memberName: s.memberName,
          status: confirmToDomain(s.status),
          confirmedAt: sameMember ? prev.confirmedAt : null,
          declineReason: sameMember ? prev.declineReason : null,
          sortOrder: i,
        ),
      );
    }
    await events.saveCrewSlots(clubId, eventId, out);
  }

  Future<Map<String, String>> _roster() async {
    try {
      final list = await members.watchMembers(clubId).first;
      return {
        for (final m in list)
          '${m.firstName} ${m.lastName}'.trim().toLowerCase(): m.id,
      };
    } catch (_) {
      return const {};
    }
  }

  /// Slot member ids from the UI may be placeholders; match by name.
  static String? _resolveMember(CrewSlot s, Map<String, String> roster) {
    if (isUuid(s.memberId)) return s.memberId;
    final name = s.memberName?.trim().toLowerCase();
    if (name == null || name.isEmpty) return null;
    return roster[name];
  }

  @override
  Future<void> deleteEvent(String eventId) => events.deleteEvent(eventId);

  @override
  Future<void> bulkCancelEvents(List<String> eventIds) async {
    for (final id in eventIds) {
      final e = await events.getEvent(id);
      if (e == null) continue;
      await events.saveEvent(e.copyWith(status: d.EventStatus.cancelled));
    }
  }

  @override
  Future<void> updateCrewSlots(String eventId, List<CrewSlot> slots) =>
      _saveSlots(eventId, slots);

  @override
  Future<void> updateConfirmation(
    String eventId,
    CrewRole role,
    ConfirmationStatus status, {
    String? reason,
  }) async {
    final me = await members.watchMyMember(clubId).first;
    final slots = await events.watchCrewSlots(eventId).first;
    final matching = slots.where((s) => roleFromDomain(s.role) == role);
    final mine =
        matching.where((s) => me != null && s.memberId == me.id).firstOrNull ??
        matching.firstOrNull;
    if (mine == null) return;
    await events.respondToCrewSlot(
      mine.id,
      confirmToDomain(status),
      declineReason: reason,
    );
  }

  @override
  Future<void> saveSeries(SeriesDefinition series) async {
    final existing = isUuid(series.id)
        ? (await events.watchSeries(clubId).first)
              .where((s) => s.id == series.id)
              .firstOrNull
        : null;
    await events.saveSeries(
      d.SeasonSeries(
        id: existing?.id ?? '',
        clubId: clubId,
        code: existing?.code ?? seriesCode(series.name),
        name: series.name,
        startDate: series.startDate,
        endDate: series.endDate,
        dayOfWeek: series.recurringWeekday,
        color: colorToHex(series.color),
        isActive: existing?.isActive ?? true,
      ),
    );
  }

  @override
  Future<void> generateSeriesEvents(String seriesId) async {
    final series = (await events.watchSeries(clubId).first)
        .where((s) => s.id == seriesId)
        .firstOrNull;
    if (series == null ||
        series.dayOfWeek == null ||
        series.startDate == null ||
        series.endDate == null) {
      return;
    }
    final existing = await events.watchEvents(clubId).first;
    final taken = {
      for (final e in existing)
        if (e.seriesId == seriesId) _dayKey(e.eventDate),
    };
    var cursor = series.startDate!;
    while (!cursor.isAfter(series.endDate!)) {
      if (cursor.weekday == series.dayOfWeek &&
          !taken.contains(_dayKey(cursor))) {
        final id = await _saveEventRow(
          RaceEvent(
            id: '',
            name: '${series.name} ${cursor.month}/${cursor.day}',
            date: DateTime(cursor.year, cursor.month, cursor.day),
            seriesId: series.id,
            seriesName: series.name,
            status: EventStatus.scheduled,
            startTime: const TimeOfDay(hour: 13, minute: 0),
          ),
          seriesId: series.id,
        );
        await _saveSlots(id, defaultSlots);
      }
      cursor = cursor.add(const Duration(days: 1));
    }
  }

  static String _dayKey(DateTime d) => '${d.year}-${d.month}-${d.day}';

  @override
  Future<CalendarImportResult> importCalendar(
    List<Map<String, String>> mappedRows,
  ) async {
    var created = 0;
    var updated = 0;
    var skipped = 0;
    final errors = <String>[];
    final existing = await events.watchEvents(clubId).first;

    final seen = <(String, DateTime)>{};
    for (final parsed in CrewCalendarCsv.parseRows(mappedRows)) {
      switch (parsed) {
        case CsvSkip():
          skipped++;
        case CsvError(:final message):
          errors.add(message);
          skipped++;
        case CsvEvent(:final event, :final clearStartTime):
          if (!seen.add((event.name, event.date))) {
            errors.add(
              'Duplicate row: ${event.name} (${CrewCalendarCsv.formatDate(event.date)})',
            );
            skipped++;
            continue;
          }
          final dup = existing
              .where(
                (e) =>
                    e.name == event.name &&
                    _dayKey(e.eventDate) == _dayKey(event.date),
              )
              .firstOrNull;
          if (dup != null) {
            await _saveEventRow(
              event.copyWith(
                id: dup.id,
                notes: dup.notes,
                status: statusFromDomain(dup.status),
              ),
              clearStartTime: clearStartTime,
            );
            updated++;
          } else {
            final id = await _saveEventRow(event);
            if (!d.isFyiOnly(event.name)) {
              await _saveSlots(id, defaultSlots);
            }
            created++;
          }
      }
    }

    return CalendarImportResult(
      created: created,
      updated: updated,
      skipped: skipped,
      errors: errors,
    );
  }

  @override
  Future<List<Map<String, String>>> exportCalendar() async {
    final list = await events.watchEvents(clubId).first;
    return [for (final e in list) CrewCalendarCsv.toRow(eventFromDomain(e))];
  }

  @override
  Future<void> notifyCrew({
    required String eventId,
    required bool onlyUnconfirmed,
  }) async {
    final f = functions;
    if (f == null) throw StateError('Crew notifications are not configured');
    await f.call('send-crew-notification', {
      'eventId': eventId,
      'onlyUnconfirmed': onlyUnconfirmed,
    });
  }

  @override
  Future<List<String>> suggestFairAssignments(String eventId) async {
    final counts = <String, int>{};
    final slots = await events.watchClubCrewSlots(clubId).first;
    for (final s in slots) {
      final name = s.memberName;
      if (name != null && name.isNotEmpty) {
        counts.update(name, (v) => v + 1, ifAbsent: () => 1);
      }
    }
    try {
      final roster = await members.watchMembers(clubId, activeOnly: true).first;
      for (final m in roster) {
        if (!m.memberTags.contains('rc_qualified')) continue;
        final name = '${m.firstName} ${m.lastName}'.trim();
        if (name.isNotEmpty) counts.putIfAbsent(name, () => 0);
      }
    } catch (_) {}
    final sorted = counts.entries.toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    return sorted.take(4).map((e) => e.key).toList();
  }

  @override
  Future<List<CrewCandidate>> crewCandidates(String eventId) async {
    final roster = await members.watchMembers(clubId, activeOnly: true).first;
    String nameOf(d.Member m) => '${m.firstName} ${m.lastName}'.trim();
    final ids = {for (final m in roster) m.id};
    final idsByName = <String, List<String>>{};
    for (final m in roster) {
      idsByName.putIfAbsent(nameOf(m).toLowerCase(), () => []).add(m.id);
    }

    // Duties so far, counted per member: by id, or by name only when that
    // name belongs to exactly one member (older slots kept just a name).
    final duties = <String, int>{};
    final slots = await events.watchClubCrewSlots(clubId).first;
    for (final s in slots) {
      var id = ids.contains(s.memberId) ? s.memberId : null;
      if (id == null) {
        final same = idsByName[s.memberName?.trim().toLowerCase() ?? ''];
        if (same != null && same.length == 1) id = same.single;
      }
      if (id != null) duties.update(id, (v) => v + 1, ifAbsent: () => 1);
    }

    final out = [
      for (final m in roster)
        if (nameOf(m).isNotEmpty)
          CrewCandidate(
            memberId: m.id,
            name: nameOf(m),
            duties: duties[m.id] ?? 0,
            eligible:
                m.memberTags.contains('rc_qualified') ||
                duties.containsKey(m.id),
          ),
    ];
    out.sort((a, b) {
      if (a.eligible != b.eligible) return a.eligible ? -1 : 1;
      final byDuties = a.duties.compareTo(b.duties);
      if (byDuties != 0) return byDuties;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return out;
  }
}

/// Latest-value combination of three streams; emits once all three have.
Stream<R> _combine3<A, B, C, R>(
  Stream<A> a,
  Stream<B> b,
  Stream<C> c,
  R Function(A, B, C) combine,
) {
  late StreamController<R> ctrl;
  final subs = <StreamSubscription<Object?>>[];
  A? va;
  B? vb;
  C? vc;
  var has = 0;
  void emit() {
    if (has == 7) ctrl.add(combine(va as A, vb as B, vc as C));
  }

  ctrl = StreamController<R>(
    onListen: () {
      subs
        ..add(
          a.listen((v) {
            va = v;
            has |= 1;
            emit();
          }, onError: ctrl.addError),
        )
        ..add(
          b.listen((v) {
            vb = v;
            has |= 2;
            emit();
          }, onError: ctrl.addError),
        )
        ..add(
          c.listen((v) {
            vc = v;
            has |= 4;
            emit();
          }, onError: ctrl.addError),
        );
    },
    onCancel: () async {
      for (final s in subs) {
        await s.cancel();
      }
      await ctrl.close();
    },
  );
  return ctrl.stream;
}
