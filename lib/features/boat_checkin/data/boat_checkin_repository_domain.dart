import 'package:raceday_domain/data.dart' as d;

import '../../courses/data/models/fleet.dart';
import '../domain/boat_checkin_repository.dart';
import 'models/boat.dart';
import 'models/boat_checkin.dart';

/// BoatCheckinRepository over the backend-neutral domain repositories
/// (Supabase today). The app's Boat.fleet is a fleet name; Postgres stores
/// the fleet id, so the club's fleets are kept to translate.
class DomainBoatCheckinRepository extends BoatCheckinRepository {
  DomainBoatCheckinRepository({
    required this.clubId,
    required this.checkins,
    required this.boats,
    required this.events,
  });

  final String clubId;
  final d.CheckinRepository checkins;
  final d.BoatRepository boats;
  final d.RaceEventRepository events;

  List<d.Fleet>? _fleets;
  Future<List<d.Fleet>> _allFleets() async =>
      _fleets ??= await boats.watchFleets(clubId).first;

  // ── mapping ──────────────────────────────────────────────────────────

  static BoatCheckin checkinFrom(d.BoatCheckin c) => BoatCheckin(
    id: c.id,
    eventId: c.eventId,
    boatId: c.boatId ?? '',
    sailNumber: c.sailNumber,
    boatName: c.boatName,
    skipperName: c.skipperName,
    boatClass: c.boatClass,
    checkedInAt: c.checkedInAt ?? DateTime.now(),
    checkedInBy: c.method.name,
    crewCount: c.crewCount,
    crewNames: c.crewNames,
    safetyEquipmentVerified: c.safetyEquipmentVerified,
    phrfRating: c.phrfRating,
    notes: c.notes,
  );

  /// The app's checkedInBy is a label ('PRO', 'admin_late'), not a user;
  /// the server records the signed-in user.
  d.BoatCheckin checkinTo(BoatCheckin c) => d.BoatCheckin(
    id: c.id,
    clubId: clubId,
    eventId: c.eventId,
    sailNumber: c.sailNumber,
    boatId: c.boatId.isEmpty ? null : c.boatId,
    boatName: c.boatName,
    skipperName: c.skipperName,
    boatClass: c.boatClass,
    phrfRating: c.phrfRating,
    checkedInAt: c.checkedInAt,
    method: c.checkedInBy == 'self' ? d.CheckinMethod.self : d.CheckinMethod.rc,
    crewCount: c.crewCount,
    crewNames: c.crewNames,
    safetyEquipmentVerified: c.safetyEquipmentVerified,
    notes: c.notes,
  );

  static Boat boatFrom(d.Boat b, List<d.Fleet> fleets) => Boat(
    id: b.id,
    sailNumber: b.sailNumber,
    boatName: b.boatName,
    ownerName: b.ownerName,
    boatClass: b.boatClass,
    phrfRating: b.phrfRating,
    lastRacedAt: b.lastRacedAt,
    raceCount: b.raceCount,
    isActive: b.isActive,
    isRCFleet: b.isRcFleet,
    phone: b.phone,
    email: b.email,
    fleet: fleets.where((f) => f.id == b.fleetId).firstOrNull?.name,
  );

  d.Boat boatTo(Boat b, List<d.Fleet> fleets) => d.Boat(
    id: b.id,
    clubId: clubId,
    sailNumber: b.sailNumber,
    boatName: b.boatName,
    ownerName: b.ownerName,
    boatClass: b.boatClass,
    fleetId: fleets.where((f) => f.name == b.fleet).firstOrNull?.id,
    phrfRating: b.phrfRating,
    phone: b.phone,
    email: b.email,
    isActive: b.isActive,
    isRcFleet: b.isRCFleet,
    raceCount: b.raceCount,
    lastRacedAt: b.lastRacedAt,
  );

  static Fleet fleetFrom(d.Fleet f) => Fleet(
    id: f.id,
    name: f.name,
    type: f.type.wire,
    description: f.description,
  );

  // ── check-ins ────────────────────────────────────────────────────────

  @override
  Stream<List<BoatCheckin>> watchCheckins(String eventId) =>
      checkins.watchCheckins(eventId).map((l) => l.map(checkinFrom).toList());

  @override
  Future<void> checkInBoat(BoatCheckin checkin) async {
    await checkins.saveCheckin(checkinTo(checkin));
    if (checkin.boatId.isEmpty) return;
    final boat = await boats.getBoat(checkin.boatId);
    if (boat == null) return;
    await boats.saveBoat(
      boat.copyWith(raceCount: boat.raceCount + 1, lastRacedAt: DateTime.now()),
    );
  }

  @override
  Future<void> removeCheckin(String checkinId) =>
      checkins.deleteCheckin(checkinId);

  @override
  Future<void> closeCheckins(String eventId) =>
      events.updateSession(eventId, checkinsClosed: true);

  @override
  Stream<bool> watchCheckinsClosed(String eventId) =>
      events.watchEvent(eventId).map((e) => e?.checkinsClosed ?? false);

  // ── fleet ────────────────────────────────────────────────────────────

  @override
  Stream<List<Boat>> watchFleet() =>
      boats.watchBoats(clubId, activeOnly: false).asyncMap((l) async {
        final fleets = await _allFleets();
        return [for (final b in l) boatFrom(b, fleets)];
      });

  @override
  Future<Boat?> getBoat(String boatId) async {
    final b = await boats.getBoat(boatId);
    return b == null ? null : boatFrom(b, await _allFleets());
  }

  @override
  Future<void> saveBoat(Boat boat) async {
    await boats.saveBoat(boatTo(boat, await _allFleets()));
  }

  @override
  Future<void> deleteBoat(String boatId) => boats.deleteBoat(boatId);

  @override
  Future<void> importFleetFromCsv(String csvContent) async {
    final lines = csvContent.split('\n');
    if (lines.length < 2) return;
    final headers = parseCsvLine(
      lines.first,
    ).map((h) => h.toLowerCase()).toList();
    String col(List<String> cols, String name) {
      final i = headers.indexOf(name);
      return i >= 0 && i < cols.length ? cols[i] : '';
    }

    for (final line in lines.skip(1)) {
      if (line.trim().isEmpty) continue;
      final cols = parseCsvLine(line.trim());
      final sail = col(cols, 'sail');
      if (sail.isEmpty) continue;
      final existing = await boats.findBySailNumber(clubId, sail);
      final base = existing ?? d.Boat(id: '', clubId: clubId, sailNumber: sail);
      await boats.saveBoat(
        base.copyWith(
          boatName: col(cols, 'boat name'),
          ownerName: col(cols, 'owner'),
          boatClass: col(cols, 'class'),
          phrfRating: int.tryParse(col(cols, 'phrf')) ?? base.phrfRating,
        ),
      );
    }
  }

  /// One CSV line, honouring quotes and doubled quotes.
  static List<String> parseCsvLine(String line) {
    final result = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++;
        } else {
          inQuotes = !inQuotes;
        }
      } else if (ch == ',' && !inQuotes) {
        result.add(buf.toString().trim());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    result.add(buf.toString().trim());
    return result;
  }

  // ── fleet definitions ────────────────────────────────────────────────

  @override
  Stream<List<Fleet>> watchFleetDefinitions() =>
      boats.watchFleets(clubId).map((l) {
        _fleets = l;
        return l.map(fleetFrom).toList();
      });

  @override
  Future<void> saveFleetDefinition(Fleet fleet) async {
    final existing = (await _allFleets())
        .where((f) => f.id == fleet.id)
        .firstOrNull;
    await boats.saveFleet(
      d.Fleet(
        id: existing?.id ?? '',
        clubId: clubId,
        code: existing?.code ?? fleet.name,
        name: fleet.name,
        type: d.FleetType.values.firstWhere(
          (t) => t.wire == fleet.type,
          orElse: () => d.FleetType.oneDesign,
        ),
        description: fleet.description,
        sortOrder: existing?.sortOrder ?? 0,
      ),
    );
    _fleets = null;
  }

  @override
  Future<void> deleteFleetDefinition(String fleetId) async {
    await boats.deleteFleet(fleetId);
    _fleets = null;
  }

  @override
  Future<List<Boat>> getBoatsNotCheckedIn(String eventId) async {
    final done = {
      for (final c in await checkins.watchCheckins(eventId).first) c.boatId,
    };
    final fleets = await _allFleets();
    return [
      for (final b in await boats.watchBoats(clubId).first)
        if (!done.contains(b.id)) boatFrom(b, fleets),
    ];
  }
}
