import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../shared/services/audit_service.dart';
import '../../courses/data/models/fleet.dart';
import '../domain/boat_checkin_repository.dart';
import 'models/boat.dart';
import 'models/boat_checkin.dart';

class BoatCheckinRepositoryImpl implements BoatCheckinRepository {
  BoatCheckinRepositoryImpl({FirebaseFirestore? firestore, AuditService? audit})
      : _fs = firestore ?? FirebaseFirestore.instance,
        _audit = audit ?? AuditService();

  final FirebaseFirestore _fs;
  final AuditService _audit;

  CollectionReference<Map<String, dynamic>> get _checkinsCol =>
      _fs.collection('boat_checkins');
  CollectionReference<Map<String, dynamic>> get _fleetCol =>
      _fs.collection('boats');
  CollectionReference<Map<String, dynamic>> get _fleetDefsCol =>
      _fs.collection('fleet_definitions');

  // ── Firestore mapping ──

  BoatCheckin _checkinFromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    return BoatCheckin(
      id: doc.id,
      eventId: d['eventId'] as String? ?? '',
      boatId: d['boatId'] as String? ?? '',
      sailNumber: d['sailNumber'] as String? ?? '',
      boatName: d['boatName'] as String? ?? '',
      skipperName: d['skipperName'] as String? ?? '',
      boatClass: d['boatClass'] as String? ?? '',
      checkedInAt: (d['checkedInAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
      checkedInBy: d['checkedInBy'] as String? ?? '',
      crewCount: d['crewCount'] as int? ?? 0,
      crewNames: List<String>.from(d['crewNames'] ?? []),
      safetyEquipmentVerified: d['safetyEquipmentVerified'] as bool? ?? false,
      phrfRating: d['phrfRating'] as int?,
      notes: d['notes'] as String? ?? '',
    );
  }

  Map<String, dynamic> _checkinToMap(BoatCheckin c) => {
        'eventId': c.eventId,
        'boatId': c.boatId,
        'sailNumber': c.sailNumber,
        'boatName': c.boatName,
        'skipperName': c.skipperName,
        'boatClass': c.boatClass,
        'checkedInAt': Timestamp.fromDate(c.checkedInAt),
        'checkedInBy': c.checkedInBy,
        'crewCount': c.crewCount,
        'crewNames': c.crewNames,
        'safetyEquipmentVerified': c.safetyEquipmentVerified,
        'phrfRating': c.phrfRating,
        'notes': c.notes,
      };

  Boat _boatFromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data()!;
    return Boat(
      id: doc.id,
      sailNumber: d['sailNumber'] as String? ?? '',
      boatName: d['boatName'] as String? ?? '',
      ownerName: d['ownerName'] as String? ?? '',
      boatClass: d['boatClass'] as String? ?? '',
      phrfRating: d['phrfRating'] as int?,
      lastRacedAt: (d['lastRacedAt'] as Timestamp?)?.toDate(),
      raceCount: d['raceCount'] as int? ?? 0,
      isActive: d['isActive'] as bool? ?? true,
      isRCFleet: d['isRCFleet'] as bool? ?? false,
      phone: d['phone'] as String?,
      email: d['email'] as String?,
      fleet: d['fleet'] as String?,
    );
  }

  Map<String, dynamic> _boatToMap(Boat b) => {
        'sailNumber': b.sailNumber,
        'boatName': b.boatName,
        'ownerName': b.ownerName,
        'boatClass': b.boatClass,
        'phrfRating': b.phrfRating,
        'lastRacedAt':
            b.lastRacedAt != null ? Timestamp.fromDate(b.lastRacedAt!) : null,
        'raceCount': b.raceCount,
        'isActive': b.isActive,
        'isRCFleet': b.isRCFleet,
        'phone': b.phone,
        'email': b.email,
        'fleet': b.fleet,
      };

  // ── Check-ins ──

  @override
  Stream<List<BoatCheckin>> watchCheckins(String eventId) {
    return _checkinsCol
        .where('eventId', isEqualTo: eventId)
        .snapshots()
        .map((snap) {
      final list = snap.docs.map(_checkinFromDoc).toList();
      list.sort((a, b) => a.checkedInAt.compareTo(b.checkedInAt));
      return list;
    });
  }

  @override
  Future<void> checkInBoat(BoatCheckin checkin) async {
    final docRef = checkin.id.isEmpty
        ? _checkinsCol.doc()
        : _checkinsCol.doc(checkin.id);
    await docRef.set(_checkinToMap(checkin));

    // Update boat's lastRacedAt and raceCount
    if (checkin.boatId.isNotEmpty) {
      final boatDoc = await _fleetCol.doc(checkin.boatId).get();
      if (boatDoc.exists) {
        await _fleetCol.doc(checkin.boatId).update({
          'lastRacedAt': FieldValue.serverTimestamp(),
          'raceCount': FieldValue.increment(1),
        });
      }
    }
    unawaited(_audit.log(
      action: 'check_in_boat',
      entityType: 'boat_checkin',
      entityId: docRef.id,
      category: 'checkin',
      details: {'sailNumber': checkin.sailNumber, 'boatName': checkin.boatName},
    ));
  }

  @override
  Future<void> removeCheckin(String checkinId) async {
    await _checkinsCol.doc(checkinId).delete();
    unawaited(_audit.log(
      action: 'remove_checkin',
      entityType: 'boat_checkin',
      entityId: checkinId,
      category: 'checkin',
    ));
  }

  @override
  Future<void> closeCheckins(String eventId) async {
    await _fs.collection('race_events').doc(eventId).update({
      'checkinsClosed': true,
      'checkinsClosedAt': FieldValue.serverTimestamp(),
    });
    unawaited(_audit.log(
      action: 'close_checkins',
      entityType: 'race_event',
      entityId: eventId,
      category: 'checkin',
    ));
  }

  @override
  Stream<bool> watchCheckinsClosed(String eventId) {
    return _fs
        .collection('race_events')
        .doc(eventId)
        .snapshots()
        .map((snap) => snap.data()?['checkinsClosed'] as bool? ?? false);
  }

  // ── Fleet ──

  @override
  Stream<List<Boat>> watchFleet() {
    return _fleetCol
        .where('isActive', isEqualTo: true)
        .snapshots()
        .map((snap) {
      final list = snap.docs.map(_boatFromDoc).toList();
      list.sort((a, b) => a.sailNumber.compareTo(b.sailNumber));
      return list;
    });
  }

  @override
  Future<Boat?> getBoat(String boatId) async {
    final doc = await _fleetCol.doc(boatId).get();
    return doc.exists ? _boatFromDoc(doc) : null;
  }

  @override
  Future<void> saveBoat(Boat boat) async {
    if (boat.id.isEmpty) {
      await _fleetCol.add(_boatToMap(boat));
    } else {
      await _fleetCol.doc(boat.id).set(_boatToMap(boat), SetOptions(merge: true));
    }
    unawaited(_audit.log(
      action: boat.id.isEmpty ? 'create_boat' : 'update_boat',
      entityType: 'boat',
      entityId: boat.id,
      category: 'checkin',
      details: {'sailNumber': boat.sailNumber, 'boatName': boat.boatName},
    ));
  }

  @override
  Future<void> deleteBoat(String boatId) async {
    await _fleetCol.doc(boatId).update({'isActive': false});
    unawaited(_audit.log(
      action: 'deactivate_boat',
      entityType: 'boat',
      entityId: boatId,
      category: 'checkin',
    ));
  }

  static List<String> _parseCsvLine(String line) {
    final result = <String>[];
    final buf = StringBuffer();
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final ch = line[i];
      if (ch == '"') {
        if (inQuotes && i + 1 < line.length && line[i + 1] == '"') {
          buf.write('"');
          i++; // skip escaped quote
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

  @override
  Future<void> importFleetFromCsv(String csvContent) async {
    final lines = csvContent.split('\n');
    if (lines.length < 2) return;

    // Parse header
    final headers =
        _parseCsvLine(lines.first).map((h) => h.toLowerCase()).toList();
    final sailIdx = headers.indexOf('sail');
    final nameIdx = headers.indexOf('boat name');
    final ownerIdx = headers.indexOf('owner');
    final classIdx = headers.indexOf('class');
    final phrfIdx = headers.indexOf('phrf');

    for (int i = 1; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) continue;
      final cols = _parseCsvLine(line);

      final sail = sailIdx >= 0 && sailIdx < cols.length ? cols[sailIdx] : '';
      final name = nameIdx >= 0 && nameIdx < cols.length ? cols[nameIdx] : '';
      final owner =
          ownerIdx >= 0 && ownerIdx < cols.length ? cols[ownerIdx] : '';
      final cls =
          classIdx >= 0 && classIdx < cols.length ? cols[classIdx] : '';
      final phrf = phrfIdx >= 0 && phrfIdx < cols.length
          ? int.tryParse(cols[phrfIdx])
          : null;

      if (sail.isEmpty) continue;

      // Check if boat already exists by sail number
      final existing = await _fleetCol
          .where('sailNumber', isEqualTo: sail)
          .limit(1)
          .get();

      if (existing.docs.isNotEmpty) {
        await _fleetCol.doc(existing.docs.first.id).update({
          'boatName': name,
          'ownerName': owner,
          'boatClass': cls,
          // ignore: use_null_aware_elements
          if (phrf != null) 'phrfRating': phrf,
          'isActive': true,
        });
      } else {
        await _fleetCol.add({
          'sailNumber': sail,
          'boatName': name,
          'ownerName': owner,
          'boatClass': cls,
          'phrfRating': phrf,
          'raceCount': 0,
          'isActive': true,
        });
      }
    }
  }

  // ── Fleet Definitions ──

  @override
  Stream<List<Fleet>> watchFleetDefinitions() {
    return _fleetDefsCol.orderBy('name').snapshots().map((snap) {
      return snap.docs.map((doc) {
        final d = doc.data();
        return Fleet(
          id: doc.id,
          name: d['name'] as String? ?? '',
          type: d['type'] as String? ?? 'handicap',
          description: d['description'] as String? ?? '',
        );
      }).toList();
    });
  }

  @override
  Future<void> saveFleetDefinition(Fleet fleet) async {
    final data = {
      'name': fleet.name,
      'type': fleet.type,
      'description': fleet.description,
    };
    if (fleet.id.isEmpty) {
      await _fleetDefsCol.add(data);
    } else {
      await _fleetDefsCol.doc(fleet.id).set(data, SetOptions(merge: true));
    }
    unawaited(_audit.log(
      action: fleet.id.isEmpty ? 'create_fleet_def' : 'update_fleet_def',
      entityType: 'fleet_definition',
      entityId: fleet.id,
      category: 'checkin',
      details: {'name': fleet.name, 'type': fleet.type},
    ));
  }

  @override
  Future<void> deleteFleetDefinition(String fleetId) async {
    await _fleetDefsCol.doc(fleetId).delete();
    unawaited(_audit.log(
      action: 'delete_fleet_def',
      entityType: 'fleet_definition',
      entityId: fleetId,
      category: 'checkin',
    ));
  }

  @override
  Future<List<Boat>> getBoatsNotCheckedIn(String eventId) async {
    // Get all checked-in boat IDs for this event
    final checkinsSnap =
        await _checkinsCol.where('eventId', isEqualTo: eventId).get();
    final checkedInBoatIds =
        checkinsSnap.docs.map((d) => d.data()['boatId'] as String? ?? '').toSet();

    // Get all active boats
    final fleetSnap =
        await _fleetCol.where('isActive', isEqualTo: true).get();
    return fleetSnap.docs
        .map(_boatFromDoc)
        .where((b) => !checkedInBoatIds.contains(b.id))
        .toList();
  }
}
