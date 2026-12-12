import 'package:meta/meta.dart';

enum MarkType {
  permanent,
  temporary,
  government,
  harbor,
  inflatable;

  static MarkType fromWire(String? s) =>
      values.firstWhere((v) => v.name == s, orElse: () => permanent);
}

@immutable
class Mark {
  const Mark({
    required this.id,
    required this.clubId,
    required this.code,
    required this.name,
    this.type = MarkType.permanent,
    this.latitude,
    this.longitude,
    this.description,
    this.isActive = true,
  });

  final String id;
  final String clubId;
  final String code;
  final String name;
  final MarkType type;
  final double? latitude;
  final double? longitude;
  final String? description;
  final bool isActive;

  bool get hasPosition => latitude != null && longitude != null;
}

@immutable
class MarkDistance {
  const MarkDistance({
    required this.fromMarkId,
    required this.toMarkId,
    required this.distanceNm,
    required this.headingMagnetic,
  });

  final String fromMarkId;
  final String toMarkId;
  final double distanceNm;
  final double headingMagnetic;
}

@immutable
class WindGroup {
  const WindGroup({
    required this.id,
    required this.clubId,
    required this.code,
    required this.label,
    required this.windFrom,
    required this.windTo,
    this.color = '#2563EB',
    this.bgColor = '#EFF6FF',
    this.sortOrder = 0,
  });

  final String id;
  final String clubId;
  final String code;
  final String label;
  final int windFrom;
  final int windTo;
  final String color;
  final String bgColor;
  final int sortOrder;

  /// Whether [directionDeg] falls in this group's range (handles ranges
  /// that wrap through north, e.g. 320 to 20).
  bool contains(num directionDeg) {
    final d = directionDeg % 360;
    if (windFrom == 0 && windTo == 360) return true;
    return windFrom <= windTo
        ? d >= windFrom && d < windTo
        : d >= windFrom || d < windTo;
  }
}

enum Rounding { port, starboard }

enum FinishType {
  committeeBoat('committee_boat'),
  clubMark('club_mark');

  const FinishType(this.wire);
  final String wire;
  static FinishType fromWire(String? s) =>
      s == 'club_mark' ? clubMark : committeeBoat;
}

@immutable
class CourseLeg {
  const CourseLeg({
    required this.order,
    required this.markCode,
    required this.rounding,
    this.isStart = false,
    this.isFinish = false,
  });

  final int order;
  final String markCode;
  final Rounding rounding;
  final bool isStart;
  final bool isFinish;

  factory CourseLeg.fromJson(Map<String, Object?> j) => CourseLeg(
    order: (j['order'] as num?)?.toInt() ?? 0,
    markCode: j['markCode'] as String? ?? '',
    rounding: j['rounding'] == 'starboard' ? Rounding.starboard : Rounding.port,
    isStart: j['isStart'] == true,
    isFinish: j['isFinish'] == true,
  );

  Map<String, Object?> toJson() => {
    'order': order,
    'markCode': markCode,
    'rounding': rounding.name,
    'isStart': isStart,
    'isFinish': isFinish,
  };
}

@immutable
class Course {
  const Course({
    required this.id,
    required this.clubId,
    required this.courseNumber,
    required this.name,
    this.windGroupId,
    this.windDirMin,
    this.windDirMax,
    this.distanceNm = 0,
    this.legs = const [],
    this.finishType = FinishType.committeeBoat,
    this.finishMarkId,
    this.canMultiply = false,
    this.requiresInflatable = false,
    this.inflatableType,
    this.isActive = true,
    this.notes = '',
    this.sortOrder = 0,
  });

  final String id;
  final String clubId;
  final String courseNumber;
  final String name;
  final String? windGroupId;
  final int? windDirMin;
  final int? windDirMax;

  /// Nautical miles; 0 when it varies (inflatable courses).
  final double distanceNm;
  final List<CourseLeg> legs;
  final FinishType finishType;
  final String? finishMarkId;
  final bool canMultiply;
  final bool requiresInflatable;
  final String? inflatableType;
  final bool isActive;
  final String notes;
  final int sortOrder;

  /// Legs between start and finish.
  List<CourseLeg> get roundingLegs =>
      legs.where((l) => !l.isStart && !l.isFinish).toList();

  /// e.g. "START → Xp → 1s → FINISH(X)".
  String get sequenceDisplay {
    final parts = <String>['START'];
    for (final l in roundingLegs) {
      parts.add('${l.markCode}${l.rounding == Rounding.port ? 'p' : 's'}');
    }
    final finish = legs.where((l) => l.isFinish).firstOrNull;
    parts.add(
      finishType == FinishType.clubMark && finish != null
          ? 'FINISH(${finish.markCode})'
          : 'FINISH',
    );
    return parts.join(' → ');
  }
}
