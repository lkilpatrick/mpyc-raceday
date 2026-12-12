import 'package:meta/meta.dart';

enum FleetType {
  oneDesign('one_design'),
  handicap('handicap');

  const FleetType(this.wire);
  final String wire;
  static FleetType fromWire(String? s) =>
      s == 'handicap' ? handicap : oneDesign;
}

/// A racing fleet/class (e.g. Santana 22, PHRF A).
@immutable
class Fleet {
  const Fleet({
    required this.id,
    required this.clubId,
    required this.code,
    required this.name,
    this.type = FleetType.oneDesign,
    this.description = '',
    this.sortOrder = 0,
    this.isActive = true,
  });

  final String id;
  final String clubId;
  final String code;
  final String name;
  final FleetType type;
  final String description;
  final int sortOrder;
  final bool isActive;
}

@immutable
class Boat {
  const Boat({
    required this.id,
    required this.clubId,
    required this.sailNumber,
    this.boatName = '',
    this.ownerName = '',
    this.ownerMemberId,
    this.boatClass = '',
    this.fleetId,
    this.phrfRating,
    this.phone,
    this.email,
    this.isActive = true,
    this.isRcFleet = false,
    this.raceCount = 0,
    this.lastRacedAt,
  });

  final String id;
  final String clubId;
  final String sailNumber;
  final String boatName;
  final String ownerName;
  final String? ownerMemberId;
  final String boatClass;
  final String? fleetId;
  final int? phrfRating;
  final String? phone;
  final String? email;
  final bool isActive;
  final bool isRcFleet;
  final int raceCount;
  final DateTime? lastRacedAt;

  Boat copyWith({
    String? sailNumber,
    String? boatName,
    String? ownerName,
    String? ownerMemberId,
    String? boatClass,
    String? fleetId,
    int? phrfRating,
    String? phone,
    String? email,
    bool? isActive,
    bool? isRcFleet,
    int? raceCount,
    DateTime? lastRacedAt,
  }) => Boat(
    id: id,
    clubId: clubId,
    sailNumber: sailNumber ?? this.sailNumber,
    boatName: boatName ?? this.boatName,
    ownerName: ownerName ?? this.ownerName,
    ownerMemberId: ownerMemberId ?? this.ownerMemberId,
    boatClass: boatClass ?? this.boatClass,
    fleetId: fleetId ?? this.fleetId,
    phrfRating: phrfRating ?? this.phrfRating,
    phone: phone ?? this.phone,
    email: email ?? this.email,
    isActive: isActive ?? this.isActive,
    isRcFleet: isRcFleet ?? this.isRcFleet,
    raceCount: raceCount ?? this.raceCount,
    lastRacedAt: lastRacedAt ?? this.lastRacedAt,
  );
}

@immutable
class HandicapRating {
  const HandicapRating({
    required this.id,
    required this.clubId,
    required this.sailNumber,
    required this.rating,
    this.system = 'PHRF',
    this.boatId,
    this.boatClass = '',
  });

  final String id;
  final String clubId;
  final String sailNumber;
  final int rating;
  final String system;
  final String? boatId;
  final String boatClass;
}
