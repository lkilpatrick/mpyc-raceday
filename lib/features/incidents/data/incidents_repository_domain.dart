import 'dart:async';

import 'package:raceday_domain/data.dart' as d;

import '../domain/incidents_repository.dart';
import 'models/race_incident.dart';

/// [IncidentsRepository] over the backend-neutral domain repository
/// (Supabase). Comments live in their own table and are joined in.
class DomainIncidentsRepository implements IncidentsRepository {
  DomainIncidentsRepository({
    required this.clubId,
    required this.incidents,
    this.authorName = '',
  });

  final String clubId;
  final d.IncidentRepository incidents;

  /// Shown on comments this user adds.
  final String authorName;

  // ── Mapping ──

  static RaceIncidentStatus statusFromDomain(d.IncidentStatus s) =>
      RaceIncidentStatus.values.byName(s.name);
  static d.IncidentStatus statusToDomain(RaceIncidentStatus s) =>
      d.IncidentStatus.values.byName(s.name);

  static RaceIncident fromDomain(
    d.Incident i, [
    List<d.IncidentComment> comments = const [],
  ]) {
    final h = i.hearing;
    final w = i.weatherSnapshot;
    DateTime? date(Object? v) => v is String ? DateTime.tryParse(v) : null;
    List<String> strings(Object? v) =>
        v is List ? v.map((e) => '$e').toList() : const [];
    double? num_(Object? v) => v is num ? v.toDouble() : null;
    return RaceIncident(
      id: i.id,
      eventId: i.eventId ?? '',
      eventName: i.eventName,
      raceNumber: i.raceNumber ?? 0,
      reportedAt: i.reportedAt ?? DateTime.now(),
      reportedBy: i.reportedBy ?? '',
      incidentTime: i.incidentTime ?? i.reportedAt ?? DateTime.now(),
      description: i.description,
      locationOnCourse: CourseLocationOnIncident.values.firstWhere(
        (v) => v.name == i.locationOnCourse,
        orElse: () => CourseLocationOnIncident.openWater,
      ),
      locationDetail: i.locationDetail,
      courseName: i.courseName,
      involvedBoats: [
        for (final b in i.boats)
          BoatInvolved(
            boatId: b.boatId ?? '',
            sailNumber: b.sailNumber,
            boatName: b.boatName,
            skipperName: b.skipperName,
            role: BoatInvolvedRole.values.byName(b.role.name),
            boatClass: b.boatClass,
          ),
      ],
      rulesAlleged: i.rulesAlleged,
      status: statusFromDomain(i.status),
      hearing: h == null
          ? null
          : HearingInfo(
              scheduledAt: date(h['scheduledAt']),
              location: h['location'] as String?,
              juryMembers: strings(h['juryMembers']),
              findingOfFact: h['findingOfFact'] as String? ?? '',
              rulesBroken: strings(h['rulesBroken']),
              penalty: h['penalty'] as String? ?? '',
              decisionNotes: h['decisionNotes'] as String? ?? '',
            ),
      resolution: i.resolution,
      penaltyApplied: i.penaltyApplied,
      witnesses: i.witnesses,
      attachments: i.attachments,
      comments: [
        for (final c in comments)
          IncidentComment(
            id: c.id,
            authorId: c.authorId ?? '',
            authorName: c.authorName,
            text: c.text,
            createdAt: c.createdAt ?? DateTime.now(),
          ),
      ],
      weatherSnapshot: w == null
          ? null
          : WeatherSnapshot(
              windSpeedKts: num_(w['windSpeedKts']),
              windSpeedMph: num_(w['windSpeedMph']),
              windDirDeg: num_(w['windDirDeg'])?.toInt(),
              windDirLabel: w['windDirLabel'] as String?,
              gustKts: num_(w['gustKts']),
              tempF: num_(w['tempF']),
              humidity: num_(w['humidity']),
              pressureInHg: num_(w['pressureInHg']),
              source: w['source'] as String?,
              stationName: w['stationName'] as String?,
            ),
    );
  }

  static Map<String, Object?> hearingToMap(HearingInfo h) => {
    'scheduledAt': h.scheduledAt?.toUtc().toIso8601String(),
    'location': h.location,
    'juryMembers': h.juryMembers,
    'findingOfFact': h.findingOfFact,
    'rulesBroken': h.rulesBroken,
    'penalty': h.penalty,
    'decisionNotes': h.decisionNotes,
  };

  d.Incident toDomain(RaceIncident i) {
    final w = i.weatherSnapshot;
    String? nonEmpty(String s) => s.isEmpty ? null : s;
    return d.Incident(
      id: i.id,
      clubId: clubId,
      eventId: nonEmpty(i.eventId),
      eventName: i.eventName,
      raceNumber: i.raceNumber == 0 ? null : i.raceNumber,
      reportedBy: nonEmpty(i.reportedBy),
      reportedAt: i.reportedAt,
      incidentTime: i.incidentTime,
      description: i.description,
      locationOnCourse: i.locationOnCourse.name,
      locationDetail: i.locationDetail,
      courseName: i.courseName,
      rulesAlleged: i.rulesAlleged,
      status: statusToDomain(i.status),
      hearing: i.hearing == null ? null : hearingToMap(i.hearing!),
      resolution: i.resolution,
      penaltyApplied: i.penaltyApplied,
      witnesses: i.witnesses,
      attachments: i.attachments,
      weatherSnapshot: w == null
          ? null
          : {
              'windSpeedKts': w.windSpeedKts,
              'windSpeedMph': w.windSpeedMph,
              'windDirDeg': w.windDirDeg,
              'windDirLabel': w.windDirLabel,
              'gustKts': w.gustKts,
              'tempF': w.tempF,
              'humidity': w.humidity,
              'pressureInHg': w.pressureInHg,
              'source': w.source,
              'stationName': w.stationName,
            },
      boats: [
        for (final b in i.involvedBoats)
          d.IncidentBoat(
            role: d.IncidentBoatRole.values.byName(b.role.name),
            boatId: nonEmpty(b.boatId),
            sailNumber: b.sailNumber,
            boatName: b.boatName,
            skipperName: b.skipperName,
            boatClass: b.boatClass,
          ),
      ],
    );
  }

  Future<RaceIncident> _withComments(d.Incident i) async {
    List<d.IncidentComment> comments = const [];
    try {
      comments = await incidents.watchComments(i.id).first;
    } catch (_) {}
    return fromDomain(i, comments);
  }

  // ── IncidentsRepository ──

  @override
  Stream<List<RaceIncident>> watchIncidents({String? eventId}) => incidents
      .watchIncidents(clubId, eventId: eventId)
      .asyncMap((list) => Future.wait(list.map(_withComments)));

  @override
  Future<RaceIncident?> getIncident(String id) async {
    final i = await incidents.getIncident(id);
    return i == null ? null : _withComments(i);
  }

  @override
  Future<String> createIncident(RaceIncident incident) =>
      incidents.reportIncident(toDomain(incident));

  @override
  Future<void> updateIncident(RaceIncident incident) =>
      incidents.updateIncident(toDomain(incident));

  Future<void> _patch(String id, d.Incident Function(d.Incident) f) async {
    final i = await incidents.getIncident(id);
    if (i == null) throw StateError('Incident $id not found');
    await incidents.updateIncident(f(i));
  }

  static d.Incident _copy(
    d.Incident i, {
    d.IncidentStatus? status,
    Map<String, Object?>? hearing,
    List<String>? attachments,
  }) => d.Incident(
    id: i.id,
    clubId: i.clubId,
    eventId: i.eventId,
    eventName: i.eventName,
    raceNumber: i.raceNumber,
    reportedBy: i.reportedBy,
    reportedByName: i.reportedByName,
    reportedAt: i.reportedAt,
    incidentTime: i.incidentTime,
    description: i.description,
    locationOnCourse: i.locationOnCourse,
    locationDetail: i.locationDetail,
    courseName: i.courseName,
    rulesAlleged: i.rulesAlleged,
    status: status ?? i.status,
    hearing: hearing ?? i.hearing,
    resolution: i.resolution,
    penaltyApplied: i.penaltyApplied,
    witnesses: i.witnesses,
    attachments: attachments ?? i.attachments,
    weatherSnapshot: i.weatherSnapshot,
    boats: i.boats,
  );

  @override
  Future<void> updateStatus(String id, RaceIncidentStatus status) =>
      _patch(id, (i) => _copy(i, status: statusToDomain(status)));

  @override
  Future<void> deleteIncident(String id) => incidents.deleteIncident(id);

  @override
  Future<void> addComment(String incidentId, IncidentComment comment) =>
      incidents.addComment(
        clubId,
        incidentId,
        comment.text,
        authorName: comment.authorName.isNotEmpty
            ? comment.authorName
            : authorName,
      );

  @override
  Future<void> updateHearing(String incidentId, HearingInfo hearing) =>
      _patch(incidentId, (i) => _copy(i, hearing: hearingToMap(hearing)));

  @override
  Future<void> addAttachment(String incidentId, String attachmentUrl) => _patch(
    incidentId,
    (i) => _copy(i, attachments: [...i.attachments, attachmentUrl]),
  );
}
