import 'package:meta/meta.dart';

enum IncidentStatus {
  reported('reported'),
  protestFiled('protest_filed'),
  hearingScheduled('hearing_scheduled'),
  hearingComplete('hearing_complete'),
  resolved('resolved'),
  withdrawn('withdrawn');

  const IncidentStatus(this.wire);
  final String wire;
  static IncidentStatus fromWire(String? s) =>
      values.firstWhere((v) => v.wire == s, orElse: () => reported);
}

enum IncidentBoatRole {
  protesting,
  protested,
  witness;

  static IncidentBoatRole fromWire(String? s) =>
      values.firstWhere((v) => v.name == s, orElse: () => witness);
}

@immutable
class IncidentBoat {
  const IncidentBoat({
    required this.role,
    this.boatId,
    this.sailNumber = '',
    this.boatName = '',
    this.skipperName = '',
    this.boatClass = '',
  });

  final IncidentBoatRole role;
  final String? boatId;
  final String sailNumber;
  final String boatName;
  final String skipperName;
  final String boatClass;
}

@immutable
class IncidentComment {
  const IncidentComment({
    required this.id,
    required this.text,
    this.authorId,
    this.authorName = '',
    this.createdAt,
  });
  final String id;
  final String text;
  final String? authorId;
  final String authorName;
  final DateTime? createdAt;
}

@immutable
class Incident {
  const Incident({
    required this.id,
    required this.clubId,
    this.eventId,
    this.eventName = '',
    this.raceNumber,
    this.reportedBy,
    this.reportedByName = '',
    this.reportedAt,
    this.incidentTime,
    this.description = '',
    this.locationOnCourse,
    this.locationDetail = '',
    this.courseName = '',
    this.rulesAlleged = const [],
    this.status = IncidentStatus.reported,
    this.hearing,
    this.resolution = '',
    this.penaltyApplied = '',
    this.witnesses = const [],
    this.attachments = const [],
    this.weatherSnapshot,
    this.boats = const [],
  });

  final String id;
  final String clubId;
  final String? eventId;
  final String eventName;
  final int? raceNumber;
  final String? reportedBy;
  final String reportedByName;
  final DateTime? reportedAt;
  final DateTime? incidentTime;
  final String description;
  final String? locationOnCourse;
  final String locationDetail;
  final String courseName;
  final List<String> rulesAlleged;
  final IncidentStatus status;

  /// {scheduledAt, location, juryMembers[], findingOfFact, rulesBroken[], penalty, decisionNotes}
  final Map<String, Object?>? hearing;
  final String resolution;
  final String penaltyApplied;
  final List<String> witnesses;

  /// Storage paths.
  final List<String> attachments;
  final Map<String, Object?>? weatherSnapshot;
  final List<IncidentBoat> boats;
}

abstract interface class IncidentRepository {
  Stream<List<Incident>> watchIncidents(String clubId, {String? eventId});
  Future<Incident?> getIncident(String incidentId);

  /// Creates the incident and its boats; returns the id.
  Future<String> reportIncident(Incident incident);
  Future<void> updateIncident(Incident incident);
  Future<void> deleteIncident(String incidentId);

  Stream<List<IncidentComment>> watchComments(String incidentId);
  Future<void> addComment(
    String clubId,
    String incidentId,
    String text, {
    required String authorName,
  });
}
