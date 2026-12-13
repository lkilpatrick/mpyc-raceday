import 'package:raceday_domain/data.dart';

import 'rows.dart';

// ── clubs ──────────────────────────────────────────────────────────────
Club clubFromRow(Row r) => Club(
  id: r['id'] as String,
  slug: r['slug'] as String,
  name: r['name'] as String,
  shortName: r['short_name'] as String,
  timezone: r['timezone'] as String? ?? 'America/Los_Angeles',
  homeLat: dbl(r['home_lat']),
  homeLon: dbl(r['home_lon']),
  branding: jsonMap(r['branding']),
);

Set<AppRole> rolesFrom(Object? v) =>
    strList(v).map(AppRole.fromWire).whereType<AppRole>().toSet();

List<String> rolesTo(Set<AppRole> roles) => roles.map((r) => r.wire).toList();

// ── members ────────────────────────────────────────────────────────────
Member memberFromRow(Row r) => Member(
  id: r['id'] as String,
  clubId: r['club_id'] as String,
  userId: r['user_id'] as String?,
  firstName: r['first_name'] as String? ?? '',
  lastName: r['last_name'] as String? ?? '',
  email: r['email'] as String?,
  mobileNumber: r['mobile_number'] as String?,
  memberNumber: r['member_number'] as String?,
  membershipStatus: r['membership_status'] as String?,
  membershipCategory: r['membership_category'] as String?,
  memberTags: strList(r['member_tags']),
  clubspotId: r['clubspot_id'] as String?,
  signalNumber: r['signal_number'] as String?,
  boatName: r['boat_name'] as String?,
  sailNumber: r['sail_number'] as String?,
  boatClass: r['boat_class'] as String?,
  phrfRating: integer(r['phrf_rating']),
  emergencyContactName: r['emergency_contact_name'] as String?,
  emergencyContactPhone: r['emergency_contact_phone'] as String?,
  profilePhotoUrl: r['profile_photo_url'] as String?,
  boatPhotoUrl: r['boat_photo_url'] as String?,
  appMode: r['app_mode'] as String?,
  notificationsEnabled: r['notifications_enabled'] as bool? ?? true,
  isActive: r['is_active'] as bool? ?? true,
  lastSyncedAt: ts(r['last_synced_at']),
  lastLoginAt: ts(r['last_login_at']),
);

Row memberToRow(Member m) => withoutEmptyId({
  'id': m.id,
  'club_id': m.clubId,
  'user_id': m.userId,
  'first_name': m.firstName,
  'last_name': m.lastName,
  'email': m.email,
  'mobile_number': m.mobileNumber,
  'member_number': m.memberNumber,
  'membership_status': m.membershipStatus,
  'membership_category': m.membershipCategory,
  'member_tags': m.memberTags,
  'clubspot_id': m.clubspotId,
  'signal_number': m.signalNumber,
  'boat_name': m.boatName,
  'sail_number': m.sailNumber,
  'boat_class': m.boatClass,
  'phrf_rating': m.phrfRating,
  'emergency_contact_name': m.emergencyContactName,
  'emergency_contact_phone': m.emergencyContactPhone,
  'profile_photo_url': m.profilePhotoUrl,
  'boat_photo_url': m.boatPhotoUrl,
  'app_mode': m.appMode,
  'notifications_enabled': m.notificationsEnabled,
  'is_active': m.isActive,
});

Row memberProfileToRow(MemberProfileUpdate u) => {
  if (u.emergencyContactName != null)
    'emergency_contact_name': u.emergencyContactName,
  if (u.emergencyContactPhone != null)
    'emergency_contact_phone': u.emergencyContactPhone,
  if (u.profilePhotoUrl != null) 'profile_photo_url': u.profilePhotoUrl,
  if (u.boatPhotoUrl != null) 'boat_photo_url': u.boatPhotoUrl,
  if (u.appMode != null) 'app_mode': u.appMode,
  if (u.notificationsEnabled != null)
    'notifications_enabled': u.notificationsEnabled,
  if (u.boatName != null) 'boat_name': u.boatName,
  if (u.sailNumber != null) 'sail_number': u.sailNumber,
  if (u.boatClass != null) 'boat_class': u.boatClass,
  if (u.phrfRating != null) 'phrf_rating': u.phrfRating,
};

// ── fleet ──────────────────────────────────────────────────────────────
Fleet fleetFromRow(Row r) => Fleet(
  id: r['id'] as String,
  clubId: r['club_id'] as String,
  code: r['code'] as String,
  name: r['name'] as String,
  type: FleetType.fromWire(r['type'] as String?),
  description: r['description'] as String? ?? '',
  sortOrder: integer(r['sort_order']) ?? 0,
  isActive: r['is_active'] as bool? ?? true,
);

Row fleetToRow(Fleet f) => withoutEmptyId({
  'id': f.id,
  'club_id': f.clubId,
  'code': f.code,
  'name': f.name,
  'type': f.type.wire,
  'description': f.description,
  'sort_order': f.sortOrder,
  'is_active': f.isActive,
});

Boat boatFromRow(Row r) => Boat(
  id: r['id'] as String,
  clubId: r['club_id'] as String,
  sailNumber: r['sail_number'] as String,
  boatName: r['boat_name'] as String? ?? '',
  ownerName: r['owner_name'] as String? ?? '',
  ownerMemberId: r['owner_member_id'] as String?,
  boatClass: r['boat_class'] as String? ?? '',
  fleetId: r['fleet_id'] as String?,
  phrfRating: integer(r['phrf_rating']),
  phone: r['phone'] as String?,
  email: r['email'] as String?,
  isActive: r['is_active'] as bool? ?? true,
  isRcFleet: r['is_rc_fleet'] as bool? ?? false,
  raceCount: integer(r['race_count']) ?? 0,
  lastRacedAt: ts(r['last_raced_at']),
);

Row boatToRow(Boat b) => withoutEmptyId({
  'id': b.id,
  'club_id': b.clubId,
  'sail_number': b.sailNumber,
  'boat_name': b.boatName,
  'owner_name': b.ownerName,
  'owner_member_id': b.ownerMemberId,
  'boat_class': b.boatClass,
  'fleet_id': b.fleetId,
  'phrf_rating': b.phrfRating,
  'phone': b.phone,
  'email': b.email,
  'is_active': b.isActive,
  'is_rc_fleet': b.isRcFleet,
  'race_count': b.raceCount,
  'last_raced_at': iso(b.lastRacedAt),
});

HandicapRating handicapFromRow(Row r) => HandicapRating(
  id: r['id'] as String,
  clubId: r['club_id'] as String,
  sailNumber: r['sail_number'] as String,
  rating: integer(r['rating'])!,
  system: r['system'] as String? ?? 'PHRF',
  boatId: r['boat_id'] as String?,
  boatClass: r['boat_class'] as String? ?? '',
);

Row handicapToRow(HandicapRating h) => withoutEmptyId({
  'id': h.id,
  'club_id': h.clubId,
  'sail_number': h.sailNumber,
  'rating': h.rating,
  'system': h.system,
  'boat_id': h.boatId,
  'boat_class': h.boatClass,
});

// ── courses ────────────────────────────────────────────────────────────
Mark markFromRow(Row r) => Mark(
  id: r['id'] as String,
  clubId: r['club_id'] as String,
  code: r['code'] as String,
  name: r['name'] as String,
  type: MarkType.fromWire(r['type'] as String?),
  latitude: dbl(r['latitude']),
  longitude: dbl(r['longitude']),
  description: r['description'] as String?,
  isActive: r['is_active'] as bool? ?? true,
);

Row markToRow(Mark m) => withoutEmptyId({
  'id': m.id,
  'club_id': m.clubId,
  'code': m.code,
  'name': m.name,
  'type': m.type.name,
  'latitude': m.latitude,
  'longitude': m.longitude,
  'description': m.description,
  'is_active': m.isActive,
});

MarkDistance markDistanceFromRow(Row r) => MarkDistance(
  fromMarkId: r['from_mark_id'] as String,
  toMarkId: r['to_mark_id'] as String,
  distanceNm: dbl(r['distance_nm'])!,
  headingMagnetic: dbl(r['heading_magnetic'])!,
);

WindGroup windGroupFromRow(Row r) => WindGroup(
  id: r['id'] as String,
  clubId: r['club_id'] as String,
  code: r['code'] as String,
  label: r['label'] as String,
  windFrom: integer(r['wind_from'])!,
  windTo: integer(r['wind_to'])!,
  color: r['color'] as String? ?? '#2563EB',
  bgColor: r['bg_color'] as String? ?? '#EFF6FF',
  sortOrder: integer(r['sort_order']) ?? 0,
);

Course courseFromRow(Row r) => Course(
  id: r['id'] as String,
  clubId: r['club_id'] as String,
  courseNumber: r['course_number'] as String,
  name: r['name'] as String,
  windGroupId: r['wind_group_id'] as String?,
  windDirMin: integer(r['wind_dir_min']),
  windDirMax: integer(r['wind_dir_max']),
  distanceNm: dbl(r['distance_nm']) ?? 0,
  legs: ((r['sequence'] as List?) ?? const [])
      .map((e) => CourseLeg.fromJson(Map<String, Object?>.from(e as Map)))
      .toList(),
  finishType: FinishType.fromWire(r['finish_type'] as String?),
  finishMarkId: r['finish_mark_id'] as String?,
  canMultiply: r['can_multiply'] as bool? ?? false,
  requiresInflatable: r['requires_inflatable'] as bool? ?? false,
  inflatableType: r['inflatable_type'] as String?,
  isActive: r['is_active'] as bool? ?? true,
  notes: r['notes'] as String? ?? '',
  sortOrder: integer(r['sort_order']) ?? 0,
);

Row courseToRow(Course c) => withoutEmptyId({
  'id': c.id,
  'club_id': c.clubId,
  'course_number': c.courseNumber,
  'name': c.name,
  'wind_group_id': c.windGroupId,
  'wind_dir_min': c.windDirMin,
  'wind_dir_max': c.windDirMax,
  'distance_nm': c.distanceNm,
  'sequence': c.legs.map((l) => l.toJson()).toList(),
  'finish_type': c.finishType.wire,
  'finish_mark_id': c.finishMarkId,
  'can_multiply': c.canMultiply,
  'requires_inflatable': c.requiresInflatable,
  'inflatable_type': c.inflatableType,
  'is_active': c.isActive,
  'notes': c.notes,
  'sort_order': c.sortOrder,
});

// ── events ─────────────────────────────────────────────────────────────
Map<String, FleetCourse> fleetCoursesFrom(Object? v) {
  final m = jsonMap(v);
  return {
    for (final e in m.entries)
      if (e.value is Map && (e.value as Map)['courseId'] is String)
        e.key: FleetCourse(
          courseId: (e.value as Map)['courseId'] as String,
          multiplier: integer((e.value as Map)['multiplier']) ?? 1,
        ),
  };
}

Map<String, Object?> fleetCoursesTo(Map<String, FleetCourse> m) => {
  for (final e in m.entries)
    e.key: {'courseId': e.value.courseId, 'multiplier': e.value.multiplier},
};

RaceEvent raceEventFromRow(Row r) => RaceEvent(
  id: r['id'] as String,
  clubId: r['club_id'] as String,
  name: r['name'] as String,
  eventDate: date(r['event_date'])!,
  seriesId: r['series_id'] as String?,
  startTime: timeMin(r['start_time']),
  status: EventStatus.fromWire(r['status'] as String?),
  description: r['description'] as String? ?? '',
  location: r['location'] as String? ?? '',
  contact: r['contact'] as String? ?? '',
  extraInfo: r['extra_info'] as String? ?? '',
  rcFleet: r['rc_fleet'] as String? ?? '',
  raceCommittee: r['race_committee'] as String? ?? '',
  notes: r['notes'] as String?,
  vhfChannel: r['vhf_channel'] as String?,
  sunsetAt: ts(r['sunset_at']),
  sessionStatus: RaceSessionStatus.fromWire(r['session_status'] as String?),
  courseId: r['course_id'] as String?,
  courseSelectedAt: ts(r['course_selected_at']),
  fleetCourses: fleetCoursesFrom(r['fleet_courses']),
  raceNumber: integer(r['race_number']) ?? 1,
  fleetClass: r['fleet_class'] as String?,
  startedAt: ts(r['started_at']),
  raceStartId: r['race_start_id'] as String?,
  startMethod: r['start_method'] as String?,
  checkinsClosed: r['checkins_closed'] as bool? ?? false,
  abandonedAt: ts(r['abandoned_at']),
  abandonedReason: r['abandoned_reason'] as String?,
  finalizedAt: ts(r['finalized_at']),
  clubspotReady: r['clubspot_ready'] as bool? ?? false,
  finishLat: dbl(r['finish_lat']),
  finishLon: dbl(r['finish_lon']),
  finishZoneRadiusM: integer(r['finish_zone_radius_m']),
  isDemo: r['is_demo'] as bool? ?? false,
);

Row raceEventToRow(RaceEvent e) => withoutEmptyId({
  'id': e.id,
  'club_id': e.clubId,
  'name': e.name,
  'event_date': dateStr(e.eventDate),
  'series_id': e.seriesId,
  'start_time': timeStr(e.startTime),
  'status': e.status.name,
  'description': e.description,
  'location': e.location,
  'contact': e.contact,
  'extra_info': e.extraInfo,
  'rc_fleet': e.rcFleet,
  'race_committee': e.raceCommittee,
  'notes': e.notes,
  'vhf_channel': e.vhfChannel,
  'sunset_at': iso(e.sunsetAt),
  'session_status': e.sessionStatus.wire,
  'course_id': e.courseId,
  'course_selected_at': iso(e.courseSelectedAt),
  'fleet_courses': fleetCoursesTo(e.fleetCourses),
  'race_number': e.raceNumber,
  'fleet_class': e.fleetClass,
  'started_at': iso(e.startedAt),
  'race_start_id': e.raceStartId,
  'start_method': e.startMethod,
  'checkins_closed': e.checkinsClosed,
  'abandoned_at': iso(e.abandonedAt),
  'abandoned_reason': e.abandonedReason,
  'finalized_at': iso(e.finalizedAt),
  'clubspot_ready': e.clubspotReady,
  'finish_lat': e.finishLat,
  'finish_lon': e.finishLon,
  'finish_zone_radius_m': e.finishZoneRadiusM,
  'is_demo': e.isDemo,
});

CrewSlot crewSlotFromRow(Row r) => CrewSlot(
  id: r['id'] as String,
  eventId: r['event_id'] as String,
  role: CrewRole.fromWire(r['role'] as String?),
  memberId: r['member_id'] as String?,
  memberName: r['member_name'] as String?,
  status: ConfirmationStatus.fromWire(r['status'] as String?),
  confirmedAt: ts(r['confirmed_at']),
  declineReason: r['decline_reason'] as String?,
  sortOrder: integer(r['sort_order']) ?? 0,
);

Row crewSlotToRow(String clubId, String eventId, CrewSlot s, int order) =>
    withoutEmptyId({
      'id': s.id,
      'club_id': clubId,
      'event_id': eventId,
      'role': s.role.wire,
      'member_id': s.memberId,
      'member_name': s.memberName,
      'status': s.status.name,
      'confirmed_at': iso(s.confirmedAt),
      'decline_reason': s.declineReason,
      'sort_order': order,
    });

SeasonSeries seriesFromRow(Row r) => SeasonSeries(
  id: r['id'] as String,
  clubId: r['club_id'] as String,
  code: r['code'] as String,
  name: r['name'] as String,
  startDate: date(r['start_date']),
  endDate: date(r['end_date']),
  dayOfWeek: integer(r['day_of_week']),
  color: r['color'] as String? ?? '#2563EB',
  isActive: r['is_active'] as bool? ?? true,
);

Row seriesToRow(SeasonSeries s) => withoutEmptyId({
  'id': s.id,
  'club_id': s.clubId,
  'code': s.code,
  'name': s.name,
  'start_date': dateStr(s.startDate),
  'end_date': dateStr(s.endDate),
  'day_of_week': s.dayOfWeek,
  'color': s.color,
  'is_active': s.isActive,
});

BoatCrewAssignment boatCrewFromRow(Row r) => BoatCrewAssignment(
  id: r['id'] as String,
  clubId: r['club_id'] as String,
  eventId: r['event_id'] as String?,
  boatId: r['boat_id'] as String?,
  crewUserId: r['crew_user_id'] as String?,
  memberId: r['member_id'] as String?,
  memberName: r['member_name'] as String? ?? '',
  role: r['role'] as String? ?? 'crew',
  status: ConfirmationStatus.fromWire(r['status'] as String?),
);

Row boatCrewToRow(BoatCrewAssignment a) => withoutEmptyId({
  'id': a.id,
  'club_id': a.clubId,
  'event_id': a.eventId,
  'boat_id': a.boatId,
  'crew_user_id': a.crewUserId,
  'member_id': a.memberId,
  'member_name': a.memberName,
  'role': a.role,
  'status': a.status.name,
});

// ── race day ───────────────────────────────────────────────────────────
RaceStart raceStartFromRow(Row r) => RaceStart(
  id: r['id'] as String,
  clubId: r['club_id'] as String,
  eventId: r['event_id'] as String,
  raceNumber: integer(r['race_number']) ?? 1,
  fleetId: r['fleet_id'] as String?,
  className: r['class_name'] as String? ?? '',
  warningSignalAt: ts(r['warning_signal_at']),
  prepSignalAt: ts(r['prep_signal_at']),
  startAt: ts(r['start_at']),
  isGeneralRecall: r['is_general_recall'] as bool? ?? false,
  isPostponed: r['is_postponed'] as bool? ?? false,
  isAbandoned: r['is_abandoned'] as bool? ?? false,
  notes: r['notes'] as String? ?? '',
  isDemo: r['is_demo'] as bool? ?? false,
);

Row raceStartToRow(RaceStart s) => withoutEmptyId({
  'id': s.id,
  'club_id': s.clubId,
  'event_id': s.eventId,
  'race_number': s.raceNumber,
  'fleet_id': s.fleetId,
  'class_name': s.className,
  'warning_signal_at': iso(s.warningSignalAt),
  'prep_signal_at': iso(s.prepSignalAt),
  'start_at': iso(s.startAt),
  'is_general_recall': s.isGeneralRecall,
  'is_postponed': s.isPostponed,
  'is_abandoned': s.isAbandoned,
  'notes': s.notes,
  'is_demo': s.isDemo,
});

BoatCheckin checkinFromRow(Row r) => BoatCheckin(
  id: r['id'] as String,
  clubId: r['club_id'] as String,
  eventId: r['event_id'] as String,
  sailNumber: r['sail_number'] as String,
  boatId: r['boat_id'] as String?,
  skipperMemberId: r['skipper_member_id'] as String?,
  skipperUserId: r['skipper_user_id'] as String?,
  boatName: r['boat_name'] as String? ?? '',
  skipperName: r['skipper_name'] as String? ?? '',
  boatClass: r['boat_class'] as String? ?? '',
  phrfRating: integer(r['phrf_rating']),
  checkedInAt: ts(r['checked_in_at']),
  checkedInBy: r['checked_in_by'] as String?,
  method: CheckinMethod.fromWire(r['checkin_method'] as String?),
  crewCount: integer(r['crew_count']) ?? 1,
  crewNames: strList(r['crew_names']),
  soulsOnBoard: integer(r['souls_on_board']),
  safetyEquipmentVerified: r['safety_equipment_verified'] as bool? ?? false,
  status: CheckinStatus.fromWire(r['status'] as String?),
  lat: dbl(r['lat']),
  lon: dbl(r['lon']),
  finishedAt: ts(r['finished_at']),
  notes: r['notes'] as String? ?? '',
  isDemo: r['is_demo'] as bool? ?? false,
);

Row checkinToRow(BoatCheckin c) => withoutEmptyId({
  'id': c.id,
  'club_id': c.clubId,
  'event_id': c.eventId,
  'sail_number': c.sailNumber,
  'boat_id': c.boatId,
  'skipper_member_id': c.skipperMemberId,
  'skipper_user_id': c.skipperUserId,
  'boat_name': c.boatName,
  'skipper_name': c.skipperName,
  'boat_class': c.boatClass,
  'phrf_rating': c.phrfRating,
  if (c.checkedInAt != null) 'checked_in_at': iso(c.checkedInAt),
  'checked_in_by': c.checkedInBy,
  'checkin_method': c.method.name,
  'crew_count': c.crewCount,
  'crew_names': c.crewNames,
  'souls_on_board': c.soulsOnBoard,
  'safety_equipment_verified': c.safetyEquipmentVerified,
  'status': c.status.wire,
  'lat': c.lat,
  'lon': c.lon,
  'finished_at': iso(c.finishedAt),
  'notes': c.notes,
  'is_demo': c.isDemo,
});

ScoreCode scoreCodeFrom(String? s) => ScoreCode.values.firstWhere(
  (c) => c.name == s,
  orElse: () => ScoreCode.finished,
);

FinishRecord finishFromRow(Row r) => FinishRecord(
  id: r['id'] as String,
  clubId: r['club_id'] as String,
  eventId: r['event_id'] as String,
  sailNumber: r['sail_number'] as String,
  raceStartId: r['race_start_id'] as String?,
  boatCheckinId: r['boat_checkin_id'] as String?,
  boatId: r['boat_id'] as String?,
  boatName: r['boat_name'] as String? ?? '',
  finishedAt: ts(r['finished_at']),
  elapsedSeconds: dbl(r['elapsed_seconds']),
  correctedSeconds: dbl(r['corrected_seconds']),
  code: scoreCodeFrom(r['score_code'] as String?),
  position: integer(r['position']),
  adjustmentNote: r['adjustment_note'] as String?,
  isDemo: r['is_demo'] as bool? ?? false,
);

Row finishToRow(FinishRecord f, {String? recordedBy}) => withoutEmptyId({
  'id': f.id,
  'club_id': f.clubId,
  'event_id': f.eventId,
  'sail_number': f.sailNumber,
  'race_start_id': f.raceStartId,
  'boat_checkin_id': f.boatCheckinId,
  'boat_id': f.boatId,
  'boat_name': f.boatName,
  'finished_at': iso(f.finishedAt),
  'elapsed_seconds': f.elapsedSeconds,
  'corrected_seconds': f.correctedSeconds,
  'score_code': f.code.name,
  'position': f.position,
  'adjustment_note': f.adjustmentNote,
  'is_demo': f.isDemo,
  'recorded_by': ?recordedBy,
});
