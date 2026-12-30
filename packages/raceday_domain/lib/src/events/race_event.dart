import 'package:meta/meta.dart';

/// A visiting regatta marked “FYI only” belongs on the calendar but
/// should never replace a club race in today's check-in and timing flows.
bool isFyiOnly(String title) => _fyiOnly.hasMatch(title);

final _fyiOnly = RegExp(r'\bFYI\s+only\b', caseSensitive: false);

enum EventStatus {
  scheduled,
  active,
  completed,
  cancelled;

  static EventStatus fromWire(String? s) =>
      values.firstWhere((v) => v.name == s, orElse: () => scheduled);
}

/// RC race-day flow for an event.
enum RaceSessionStatus {
  setup('setup'),
  checkinOpen('checkin_open'),
  startPending('start_pending'),
  running('running'),
  scoring('scoring'),
  review('review'),
  finalized('finalized'),
  abandoned('abandoned');

  const RaceSessionStatus(this.wire);
  final String wire;
  static RaceSessionStatus fromWire(String? s) =>
      values.firstWhere((v) => v.wire == s, orElse: () => setup);

  bool get isTerminal => this == finalized || this == abandoned;
}

enum CrewRole {
  pro('pro'),
  assistantPro('assistant_pro'),
  signalBoat('signal_boat'),
  markBoat('mark_boat'),
  finishBoat('finish_boat'),
  safetyBoat('safety_boat'),
  other('other');

  const CrewRole(this.wire);
  final String wire;
  static CrewRole fromWire(String? s) =>
      values.firstWhere((v) => v.wire == s, orElse: () => other);
}

enum ConfirmationStatus {
  pending,
  confirmed,
  declined;

  static ConfirmationStatus fromWire(String? s) =>
      values.firstWhere((v) => v.name == s, orElse: () => pending);
}

/// Course chosen for one fleet on race day.
@immutable
class FleetCourse {
  const FleetCourse({required this.courseId, this.multiplier = 1});
  final String courseId;
  final int multiplier;
}

/// A calendar event plus its race-day session state.
@immutable
class RaceEvent {
  const RaceEvent({
    required this.id,
    required this.clubId,
    required this.name,
    required this.eventDate,
    this.seriesId,
    this.startTime,
    this.status = EventStatus.scheduled,
    this.description = '',
    this.location = '',
    this.contact = '',
    this.extraInfo = '',
    this.rcFleet = '',
    this.raceCommittee = '',
    this.notes,
    this.vhfChannel,
    this.sunsetAt,
    this.sessionStatus = RaceSessionStatus.setup,
    this.courseId,
    this.courseSelectedAt,
    this.fleetCourses = const {},
    this.raceNumber = 1,
    this.fleetClass,
    this.startedAt,
    this.raceStartId,
    this.startMethod,
    this.checkinsClosed = false,
    this.abandonedAt,
    this.abandonedReason,
    this.finalizedAt,
    this.clubspotReady = false,
    this.finishLat,
    this.finishLon,
    this.finishZoneRadiusM,
    this.isDemo = false,
  });

  final String id;
  final String clubId;
  final String name;

  /// Calendar date (local to the club; time part is midnight).
  final DateTime eventDate;
  final String? seriesId;

  /// Scheduled local start time as minutes after midnight.
  final int? startTime;
  final EventStatus status;
  final String description;
  final String location;
  final String contact;
  final String extraInfo;
  final String rcFleet;
  final String raceCommittee;
  final String? notes;
  final String? vhfChannel;
  final DateTime? sunsetAt;

  final RaceSessionStatus sessionStatus;
  final String? courseId;
  final DateTime? courseSelectedAt;

  /// Keyed by fleet code.
  final Map<String, FleetCourse> fleetCourses;
  final int raceNumber;
  final String? fleetClass;
  final DateTime? startedAt;

  /// The race_starts row the running race uses (set when the RC starts it).
  final String? raceStartId;
  final String? startMethod;
  final bool checkinsClosed;
  final DateTime? abandonedAt;
  final String? abandonedReason;
  final DateTime? finalizedAt;
  final bool clubspotReady;
  final double? finishLat;
  final double? finishLon;
  final int? finishZoneRadiusM;
  final bool isDemo;

  RaceEvent copyWith({
    String? name,
    DateTime? eventDate,
    String? seriesId,
    int? startTime,
    bool clearStartTime = false,
    EventStatus? status,
    String? description,
    String? location,
    String? contact,
    String? extraInfo,
    String? rcFleet,
    String? raceCommittee,
    String? notes,
    String? vhfChannel,
    DateTime? sunsetAt,
    RaceSessionStatus? sessionStatus,
    String? courseId,
    DateTime? courseSelectedAt,
    Map<String, FleetCourse>? fleetCourses,
    int? raceNumber,
    String? fleetClass,
    DateTime? startedAt,
    String? raceStartId,
    String? startMethod,
    bool? checkinsClosed,
    DateTime? abandonedAt,
    String? abandonedReason,
    DateTime? finalizedAt,
    bool? clubspotReady,
    double? finishLat,
    double? finishLon,
    int? finishZoneRadiusM,
    bool? isDemo,
  }) => RaceEvent(
    id: id,
    clubId: clubId,
    name: name ?? this.name,
    eventDate: eventDate ?? this.eventDate,
    seriesId: seriesId ?? this.seriesId,
    startTime: clearStartTime ? null : startTime ?? this.startTime,
    status: status ?? this.status,
    description: description ?? this.description,
    location: location ?? this.location,
    contact: contact ?? this.contact,
    extraInfo: extraInfo ?? this.extraInfo,
    rcFleet: rcFleet ?? this.rcFleet,
    raceCommittee: raceCommittee ?? this.raceCommittee,
    notes: notes ?? this.notes,
    vhfChannel: vhfChannel ?? this.vhfChannel,
    sunsetAt: sunsetAt ?? this.sunsetAt,
    sessionStatus: sessionStatus ?? this.sessionStatus,
    courseId: courseId ?? this.courseId,
    courseSelectedAt: courseSelectedAt ?? this.courseSelectedAt,
    fleetCourses: fleetCourses ?? this.fleetCourses,
    raceNumber: raceNumber ?? this.raceNumber,
    fleetClass: fleetClass ?? this.fleetClass,
    startedAt: startedAt ?? this.startedAt,
    raceStartId: raceStartId ?? this.raceStartId,
    startMethod: startMethod ?? this.startMethod,
    checkinsClosed: checkinsClosed ?? this.checkinsClosed,
    abandonedAt: abandonedAt ?? this.abandonedAt,
    abandonedReason: abandonedReason ?? this.abandonedReason,
    finalizedAt: finalizedAt ?? this.finalizedAt,
    clubspotReady: clubspotReady ?? this.clubspotReady,
    finishLat: finishLat ?? this.finishLat,
    finishLon: finishLon ?? this.finishLon,
    finishZoneRadiusM: finishZoneRadiusM ?? this.finishZoneRadiusM,
    isDemo: isDemo ?? this.isDemo,
  );
}

/// RC duty slot on an event.
@immutable
class CrewSlot {
  const CrewSlot({
    required this.id,
    required this.eventId,
    required this.role,
    this.memberId,
    this.memberName,
    this.status = ConfirmationStatus.pending,
    this.confirmedAt,
    this.declineReason,
    this.sortOrder = 0,
  });

  final String id;
  final String eventId;
  final CrewRole role;
  final String? memberId;
  final String? memberName;
  final ConfirmationStatus status;
  final DateTime? confirmedAt;
  final String? declineReason;
  final int sortOrder;
}

@immutable
class SeasonSeries {
  const SeasonSeries({
    required this.id,
    required this.clubId,
    required this.code,
    required this.name,
    this.startDate,
    this.endDate,
    this.dayOfWeek,
    this.color = '#2563EB',
    this.isActive = true,
  });

  final String id;
  final String clubId;
  final String code;
  final String name;
  final DateTime? startDate;
  final DateTime? endDate;

  /// ISO weekday, 1 = Monday.
  final int? dayOfWeek;
  final String color;
  final bool isActive;
}

/// A boat's crew for one race (assigned by the skipper).
@immutable
class BoatCrewAssignment {
  const BoatCrewAssignment({
    required this.id,
    required this.clubId,
    this.eventId,
    this.boatId,
    this.crewUserId,
    this.memberId,
    this.memberName = '',
    this.role = 'crew',
    this.status = ConfirmationStatus.pending,
  });

  final String id;
  final String clubId;
  final String? eventId;
  final String? boatId;
  final String? crewUserId;
  final String? memberId;
  final String memberName;
  final String role;
  final ConfirmationStatus status;
}
