import 'package:meta/meta.dart';

import '../race/scoring.dart';

@immutable
class RaceStart {
  const RaceStart({
    required this.id,
    required this.clubId,
    required this.eventId,
    this.raceNumber = 1,
    this.fleetId,
    this.className = '',
    this.warningSignalAt,
    this.prepSignalAt,
    this.startAt,
    this.isGeneralRecall = false,
    this.isPostponed = false,
    this.isAbandoned = false,
    this.notes = '',
    this.isDemo = false,
  });

  final String id;
  final String clubId;
  final String eventId;
  final int raceNumber;
  final String? fleetId;
  final String className;
  final DateTime? warningSignalAt;
  final DateTime? prepSignalAt;
  final DateTime? startAt;
  final bool isGeneralRecall;
  final bool isPostponed;

  /// The race was abandoned (N flag) after this start: no finishes count.
  final bool isAbandoned;
  final String notes;
  final bool isDemo;

  /// This start no longer leads to a race that can be scored: it was
  /// recalled, postponed or abandoned. Finishes are refused.
  bool get isVoid => isGeneralRecall || isPostponed || isAbandoned;

  RaceStart copyWith({
    int? raceNumber,
    String? fleetId,
    String? className,
    DateTime? warningSignalAt,
    DateTime? prepSignalAt,
    DateTime? startAt,
    bool? isGeneralRecall,
    bool? isPostponed,
    bool? isAbandoned,
    String? notes,
  }) => RaceStart(
    id: id,
    clubId: clubId,
    eventId: eventId,
    raceNumber: raceNumber ?? this.raceNumber,
    fleetId: fleetId ?? this.fleetId,
    className: className ?? this.className,
    warningSignalAt: warningSignalAt ?? this.warningSignalAt,
    prepSignalAt: prepSignalAt ?? this.prepSignalAt,
    startAt: startAt ?? this.startAt,
    isGeneralRecall: isGeneralRecall ?? this.isGeneralRecall,
    isPostponed: isPostponed ?? this.isPostponed,
    isAbandoned: isAbandoned ?? this.isAbandoned,
    notes: notes ?? this.notes,
    isDemo: isDemo,
  );
}

enum CheckinMethod {
  rc,
  self,
  auto;

  static CheckinMethod fromWire(String? s) =>
      values.firstWhere((v) => v.name == s, orElse: () => rc);
}

enum CheckinStatus {
  checkedIn('checked_in'),
  racing('racing'),
  finished('finished'),
  dnf('dnf'),
  withdrawn('withdrawn');

  const CheckinStatus(this.wire);
  final String wire;
  static CheckinStatus fromWire(String? s) =>
      values.firstWhere((v) => v.wire == s, orElse: () => checkedIn);
}

@immutable
class BoatCheckin {
  const BoatCheckin({
    required this.id,
    required this.clubId,
    required this.eventId,
    required this.sailNumber,
    this.boatId,
    this.skipperMemberId,
    this.skipperUserId,
    this.boatName = '',
    this.skipperName = '',
    this.boatClass = '',
    this.phrfRating,
    this.checkedInAt,
    this.checkedInBy,
    this.method = CheckinMethod.rc,
    this.crewCount = 1,
    this.crewNames = const [],
    this.soulsOnBoard,
    this.safetyEquipmentVerified = false,
    this.status = CheckinStatus.checkedIn,
    this.lat,
    this.lon,
    this.finishedAt,
    this.notes = '',
    this.isDemo = false,
  });

  final String id;
  final String clubId;
  final String eventId;
  final String sailNumber;
  final String? boatId;
  final String? skipperMemberId;
  final String? skipperUserId;
  final String boatName;
  final String skipperName;
  final String boatClass;
  final int? phrfRating;
  final DateTime? checkedInAt;
  final String? checkedInBy;
  final CheckinMethod method;
  final int crewCount;
  final List<String> crewNames;
  final int? soulsOnBoard;
  final bool safetyEquipmentVerified;
  final CheckinStatus status;
  final double? lat;
  final double? lon;
  final DateTime? finishedAt;
  final String notes;
  final bool isDemo;
}

@immutable
class FinishRecord {
  const FinishRecord({
    required this.id,
    required this.clubId,
    required this.eventId,
    required this.sailNumber,
    this.raceStartId,
    this.boatCheckinId,
    this.boatId,
    this.boatName = '',
    this.finishedAt,
    this.elapsedSeconds,
    this.correctedSeconds,
    this.code = ScoreCode.finished,
    this.position,
    this.adjustmentNote,
    this.isDemo = false,
  });

  final String id;
  final String clubId;
  final String eventId;
  final String sailNumber;
  final String? raceStartId;
  final String? boatCheckinId;
  final String? boatId;
  final String boatName;
  final DateTime? finishedAt;
  final double? elapsedSeconds;
  final double? correctedSeconds;

  /// Shared with the race engine (Postgres `score_code`).
  final ScoreCode code;
  final int? position;
  final String? adjustmentNote;
  final bool isDemo;

  FinishRecord copyWith({
    DateTime? finishedAt,
    double? elapsedSeconds,
    double? correctedSeconds,
    ScoreCode? code,
    int? position,
    String? adjustmentNote,
  }) => FinishRecord(
    id: id,
    clubId: clubId,
    eventId: eventId,
    sailNumber: sailNumber,
    raceStartId: raceStartId,
    boatCheckinId: boatCheckinId,
    boatId: boatId,
    boatName: boatName,
    finishedAt: finishedAt ?? this.finishedAt,
    elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
    correctedSeconds: correctedSeconds ?? this.correctedSeconds,
    code: code ?? this.code,
    position: position ?? this.position,
    adjustmentNote: adjustmentNote ?? this.adjustmentNote,
    isDemo: isDemo,
  );
}
