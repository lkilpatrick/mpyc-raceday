import 'package:raceday_domain/data.dart';
import 'repositories_core.dart';
import 'rows.dart';

// Incidents, checklists, maintenance, weather, profiles, audit, push tokens.

// ---------------------------------------------------------------- incidents

IncidentBoat _incidentBoatFromRow(Row r) => IncidentBoat(
  role: IncidentBoatRole.fromWire(r['role'] as String?),
  boatId: r['boat_id'] as String?,
  sailNumber: r['sail_number'] as String? ?? '',
  boatName: r['boat_name'] as String? ?? '',
  skipperName: r['skipper_name'] as String? ?? '',
  boatClass: r['boat_class'] as String? ?? '',
);

Incident _incidentFromRow(Row r) => Incident(
  id: r['id'] as String,
  clubId: r['club_id'] as String,
  eventId: r['event_id'] as String?,
  eventName: r['event_name'] as String? ?? '',
  raceNumber: integer(r['race_number']),
  reportedBy: r['reported_by'] as String?,
  reportedByName: r['reported_by_name'] as String? ?? '',
  reportedAt: ts(r['reported_at']),
  incidentTime: ts(r['incident_time']),
  description: r['description'] as String? ?? '',
  locationOnCourse: r['location_on_course'] as String?,
  locationDetail: r['location_detail'] as String? ?? '',
  courseName: r['course_name'] as String? ?? '',
  rulesAlleged: strList(r['rules_alleged']),
  status: IncidentStatus.fromWire(r['status'] as String?),
  hearing: r['hearing'] == null ? null : jsonMap(r['hearing']),
  resolution: r['resolution'] as String? ?? '',
  penaltyApplied: r['penalty_applied'] as String? ?? '',
  witnesses: strList(r['witnesses']),
  attachments: strList(r['attachments']),
  weatherSnapshot: r['weather_snapshot'] == null
      ? null
      : jsonMap(r['weather_snapshot']),
  boats: r['incident_boats'] is List
      ? (r['incident_boats'] as List)
            .cast<Row>()
            .map(_incidentBoatFromRow)
            .toList()
      : const [],
);

Row _incidentToRow(Incident i) => withoutEmptyId({
  'id': i.id,
  'club_id': i.clubId,
  'event_id': i.eventId,
  'event_name': i.eventName,
  'race_number': i.raceNumber,
  'reported_by_name': i.reportedByName,
  'incident_time': iso(i.incidentTime),
  'description': i.description,
  'location_on_course': i.locationOnCourse,
  'location_detail': i.locationDetail,
  'course_name': i.courseName,
  'rules_alleged': i.rulesAlleged,
  'status': i.status.wire,
  'hearing': i.hearing,
  'resolution': i.resolution,
  'penalty_applied': i.penaltyApplied,
  'witnesses': i.witnesses,
  'attachments': i.attachments,
  'weather_snapshot': i.weatherSnapshot,
});

class SupabaseIncidentRepository extends SupabaseRepo
    implements IncidentRepository {
  SupabaseIncidentRepository(super.db);

  static const _select = '*, incident_boats(*)';

  Future<List<Incident>> _fetch(String clubId, String? eventId) async {
    var q = db.from('incidents').select(_select).eq('club_id', clubId);
    if (eventId != null) q = q.eq('event_id', eventId);
    final rows = await q.order('reported_at', ascending: false);
    return rows.map(_incidentFromRow).toList();
  }

  /// Realtime on the parent table triggers a refetch with the embedded
  /// boats, so the list always carries its boats.
  @override
  Stream<List<Incident>> watchIncidents(String clubId, {String? eventId}) =>
      streamWhere(
        'incidents',
        'club_id',
        clubId,
      ).asyncMap((_) => _fetch(clubId, eventId));

  @override
  Future<Incident?> getIncident(String incidentId) async {
    final r = await db
        .from('incidents')
        .select(_select)
        .eq('id', incidentId)
        .maybeSingle();
    return r == null ? null : _incidentFromRow(r);
  }

  Future<void> _replaceBoats(Incident i, String id) async {
    await db.from('incident_boats').delete().eq('incident_id', id);
    if (i.boats.isEmpty) return;
    await db.from('incident_boats').insert([
      for (final b in i.boats)
        {
          'club_id': i.clubId,
          'incident_id': id,
          'boat_id': b.boatId,
          'sail_number': b.sailNumber,
          'boat_name': b.boatName,
          'skipper_name': b.skipperName,
          'boat_class': b.boatClass,
          'role': b.role.name,
        },
    ]);
  }

  @override
  Future<String> reportIncident(Incident incident) async {
    final row = _incidentToRow(incident)..['reported_by'] = uid;
    final res = await db.from('incidents').insert(row).select('id').single();
    final id = res['id'] as String;
    await _replaceBoats(incident, id);
    return id;
  }

  @override
  Future<void> updateIncident(Incident incident) async {
    final row = _incidentToRow(incident)..remove('id');
    await db.from('incidents').update(row).eq('id', incident.id);
    await _replaceBoats(incident, incident.id);
  }

  @override
  Future<void> deleteIncident(String incidentId) =>
      db.from('incidents').delete().eq('id', incidentId);

  @override
  Stream<List<IncidentComment>> watchComments(String incidentId) =>
      streamWhere(
        'incident_comments',
        'incident_id',
        incidentId,
        orderBy: 'created_at',
      ).map(
        (rows) => rows
            .map(
              (r) => IncidentComment(
                id: r['id'] as String,
                text: r['text'] as String? ?? '',
                authorId: r['author_id'] as String?,
                authorName: r['author_name'] as String? ?? '',
                createdAt: ts(r['created_at']),
              ),
            )
            .toList(),
      );

  @override
  Future<void> addComment(
    String clubId,
    String incidentId,
    String text, {
    required String authorName,
  }) => db.from('incident_comments').insert({
    'club_id': clubId,
    'incident_id': incidentId,
    'author_id': uid,
    'author_name': authorName,
    'text': text,
  });
}

// --------------------------------------------------------------- checklists

class SupabaseChecklistRepository extends SupabaseRepo
    implements ChecklistRepository {
  SupabaseChecklistRepository(super.db);

  static List<Row> _jsonList(Object? v) =>
      v == null ? const [] : (v as List).cast<Row>();

  static Checklist _fromRow(Row r) => Checklist(
    id: r['id'] as String,
    clubId: r['club_id'] as String,
    name: r['name'] as String? ?? '',
    type: ChecklistType.fromWire(r['type'] as String?),
    items: _jsonList(r['items']).map(ChecklistItem.fromJson).toList(),
    version: integer(r['version']) ?? 1,
    isActive: r['is_active'] as bool? ?? true,
    lastModifiedBy: r['last_modified_by'] as String?,
    updatedAt: ts(r['updated_at']),
  );

  static ChecklistCompletion _completionFromRow(Row r) => ChecklistCompletion(
    id: r['id'] as String,
    clubId: r['club_id'] as String,
    checklistId: r['checklist_id'] as String?,
    checklistName: r['checklist_name'] as String? ?? '',
    eventId: r['event_id'] as String?,
    boatName: r['boat_name'] as String?,
    completedBy: r['completed_by'] as String?,
    startedAt: ts(r['started_at']),
    completedAt: ts(r['completed_at']),
    items: _jsonList(r['items']).map(CompletedItem.fromJson).toList(),
    signedOffBy: r['signed_off_by'] as String?,
    signedOffAt: ts(r['signed_off_at']),
    status: ChecklistCompletionStatus.fromWire(r['status'] as String?),
  );

  @override
  Stream<List<Checklist>> watchChecklists(
    String clubId, {
    bool activeOnly = true,
  }) => streamWhere('checklists', 'club_id', clubId, orderBy: 'name').map(
    (rows) =>
        rows.map(_fromRow).where((c) => !activeOnly || c.isActive).toList(),
  );

  @override
  Future<String> saveChecklist(Checklist c) => upsertReturningId(
    'checklists',
    withoutEmptyId({
      'id': c.id,
      'club_id': c.clubId,
      'name': c.name,
      'type': c.type.wire,
      'items': [for (final i in c.items) i.toJson()],
      'version': c.version,
      'is_active': c.isActive,
      'last_modified_by': uid,
    }),
  );

  @override
  Future<void> deleteChecklist(String checklistId) =>
      db.from('checklists').delete().eq('id', checklistId);

  @override
  Stream<List<ChecklistCompletion>> watchCompletions(
    String clubId, {
    String? eventId,
  }) =>
      streamWhere(
        'checklist_completions',
        'club_id',
        clubId,
        orderBy: 'started_at',
        ascending: false,
      ).map(
        (rows) => rows
            .map(_completionFromRow)
            .where((c) => eventId == null || c.eventId == eventId)
            .toList(),
      );

  @override
  Future<String> saveCompletion(ChecklistCompletion c) => upsertReturningId(
    'checklist_completions',
    withoutEmptyId({
      'id': c.id,
      'club_id': c.clubId,
      'checklist_id': c.checklistId,
      'checklist_name': c.checklistName,
      'event_id': c.eventId,
      'boat_name': c.boatName,
      'completed_by': c.completedBy ?? uid,
      if (c.startedAt != null) 'started_at': iso(c.startedAt),
      'completed_at': iso(c.completedAt),
      'items': [for (final i in c.items) i.toJson()],
      'status': c.status.wire,
    }),
  );

  @override
  Future<void> signOff(String completionId) => db
      .from('checklist_completions')
      .update({
        'signed_off_by': uid,
        'signed_off_at': DateTime.now().toUtc().toIso8601String(),
        'status': ChecklistCompletionStatus.signedOff.wire,
      })
      .eq('id', completionId);
}

// -------------------------------------------------------------- maintenance

class SupabaseMaintenanceRepository extends SupabaseRepo
    implements MaintenanceRepository {
  SupabaseMaintenanceRepository(super.db);

  static MaintenanceRequest _fromRow(Row r) => MaintenanceRequest(
    id: r['id'] as String,
    clubId: r['club_id'] as String,
    title: r['title'] as String? ?? '',
    boatId: r['boat_id'] as String?,
    boatName: r['boat_name'] as String? ?? '',
    description: r['description'] as String? ?? '',
    priority: MaintenancePriority.fromWire(r['priority'] as String?),
    category: MaintenanceCategory.fromWire(r['category'] as String?),
    status: MaintenanceStatus.fromWire(r['status'] as String?),
    reportedBy: r['reported_by'] as String?,
    reportedByName: r['reported_by_name'] as String? ?? '',
    reportedAt: ts(r['reported_at']),
    assignedTo: r['assigned_to'] as String?,
    photos: strList(r['photos']),
    completedAt: ts(r['completed_at']),
    completionNotes: r['completion_notes'] as String?,
    estimatedCost: dbl(r['estimated_cost']),
  );

  static ScheduledMaintenance _scheduledFromRow(Row r) => ScheduledMaintenance(
    id: r['id'] as String,
    clubId: r['club_id'] as String,
    title: r['title'] as String? ?? '',
    intervalDays: integer(r['interval_days']) ?? 1,
    boatId: r['boat_id'] as String?,
    boatName: r['boat_name'] as String? ?? '',
    description: r['description'] as String? ?? '',
    lastCompletedAt: ts(r['last_completed_at']),
    nextDueAt: ts(r['next_due_at']),
  );

  @override
  Stream<List<MaintenanceRequest>> watchRequests(String clubId) => streamWhere(
    'maintenance_requests',
    'club_id',
    clubId,
    orderBy: 'reported_at',
    ascending: false,
  ).map((rows) => rows.map(_fromRow).toList());

  @override
  Future<String> saveRequest(MaintenanceRequest m) {
    final isNew = m.id.isEmpty;
    return upsertReturningId(
      'maintenance_requests',
      withoutEmptyId({
        'id': m.id,
        'club_id': m.clubId,
        'boat_id': m.boatId,
        'boat_name': m.boatName,
        'title': m.title,
        'description': m.description,
        'priority': m.priority.name,
        'category': m.category.name,
        'status': m.status.wire,
        if (isNew) 'reported_by': uid,
        'reported_by_name': m.reportedByName,
        'assigned_to': m.assignedTo,
        'photos': m.photos,
        'completed_at': iso(m.completedAt),
        'completion_notes': m.completionNotes,
        'estimated_cost': m.estimatedCost,
      }),
    );
  }

  @override
  Future<void> deleteRequest(String requestId) =>
      db.from('maintenance_requests').delete().eq('id', requestId);

  @override
  Stream<List<MaintenanceComment>> watchComments(String requestId) =>
      streamWhere(
        'maintenance_comments',
        'request_id',
        requestId,
        orderBy: 'created_at',
      ).map(
        (rows) => rows
            .map(
              (r) => MaintenanceComment(
                id: r['id'] as String,
                text: r['text'] as String? ?? '',
                authorId: r['author_id'] as String?,
                authorName: r['author_name'] as String? ?? '',
                photoPath: r['photo_path'] as String?,
                createdAt: ts(r['created_at']),
              ),
            )
            .toList(),
      );

  @override
  Future<void> addComment(
    String clubId,
    String requestId,
    String text, {
    required String authorName,
    String? photoPath,
  }) => db.from('maintenance_comments').insert({
    'club_id': clubId,
    'request_id': requestId,
    'author_id': uid,
    'author_name': authorName,
    'text': text,
    'photo_path': photoPath,
  });

  @override
  Stream<List<ScheduledMaintenance>> watchSchedule(String clubId) =>
      streamWhere(
        'scheduled_maintenance',
        'club_id',
        clubId,
        orderBy: 'next_due_at',
      ).map((rows) => rows.map(_scheduledFromRow).toList());

  @override
  Future<String> saveScheduled(ScheduledMaintenance s) => upsertReturningId(
    'scheduled_maintenance',
    withoutEmptyId({
      'id': s.id,
      'club_id': s.clubId,
      'boat_id': s.boatId,
      'boat_name': s.boatName,
      'title': s.title,
      'description': s.description,
      'interval_days': s.intervalDays,
      'last_completed_at': iso(s.lastCompletedAt),
      'next_due_at': iso(s.nextDueAt),
    }),
  );

  @override
  Future<void> deleteScheduled(String id) =>
      db.from('scheduled_maintenance').delete().eq('id', id);
}

// ------------------------------------------------------------------ weather

class SupabaseWeatherRepository extends SupabaseRepo
    implements WeatherRepository {
  SupabaseWeatherRepository(super.db);

  static StationReading _stationFromRow(Row r) => StationReading(
    stationId: r['station_id'] as String,
    stationName: r['station_name'] as String? ?? '',
    stationType: r['station_type'] as String?,
    stationLat: dbl(r['station_lat']),
    stationLon: dbl(r['station_lon']),
    isPrimary: r['is_primary'] as bool? ?? false,
    dirDeg: integer(r['dir_deg']),
    speedKts: dbl(r['speed_kts']),
    gustKts: dbl(r['gust_kts']),
    tempF: dbl(r['temp_f']),
    waterTempF: dbl(r['water_temp_f']),
    humidity: dbl(r['humidity']),
    pressureInHg: dbl(r['pressure_inhg']),
    textDescription: r['text_description'] as String?,
    source: r['source'] as String? ?? 'unknown',
    error: r['error'] as String?,
    observedAt: ts(r['observed_at']),
    fetchedAt: ts(r['fetched_at']),
  );

  static WeatherEntry _entryFromRow(Row r) => WeatherEntry(
    id: r['id'] as String,
    clubId: r['club_id'] as String,
    eventId: r['event_id'] as String?,
    observedAt: ts(r['observed_at']),
    source: r['source'] as String? ?? 'manual',
    tag: r['tag'] as String? ?? 'routine',
    windSpeedKts: dbl(r['wind_speed_kts']),
    windGustKts: dbl(r['wind_gust_kts']),
    windDirectionDeg: integer(r['wind_direction_deg']),
    windDirectionLabel: r['wind_direction_label'] as String?,
    temperatureF: dbl(r['temperature_f']),
    humidity: dbl(r['humidity']),
    pressureMb: dbl(r['pressure_mb']),
    visibility: r['visibility'] as String?,
    seaState: r['sea_state'] as String?,
    precipitation: r['precipitation'] as String?,
    forecastSummary: r['forecast_summary'] as String?,
    notes: r['notes'] as String? ?? '',
    loggedBy: r['logged_by'] as String?,
  );

  @override
  Stream<List<StationReading>> watchStations(String clubId) =>
      streamWhere(
        'weather_current',
        'club_id',
        clubId,
        primaryKey: const ['club_id', 'station_id'],
      ).map(
        (rows) => rows.map(_stationFromRow).toList()
          ..sort(
            (a, b) => a.isPrimary == b.isPrimary
                ? a.stationName.compareTo(b.stationName)
                : (a.isPrimary ? -1 : 1),
          ),
      );

  @override
  Stream<List<WeatherEntry>> watchEntries(
    String clubId, {
    String? eventId,
    int limit = 200,
  }) =>
      (eventId == null
              ? streamWhere(
                  'weather_entries',
                  'club_id',
                  clubId,
                  orderBy: 'observed_at',
                  ascending: false,
                  limit: limit,
                )
              : streamWhere(
                  'weather_entries',
                  'event_id',
                  eventId,
                  orderBy: 'observed_at',
                  ascending: false,
                  limit: limit,
                ))
          .map((rows) => rows.map(_entryFromRow).toList());

  @override
  Future<String> saveEntry(WeatherEntry e) => upsertReturningId(
    'weather_entries',
    withoutEmptyId({
      'id': e.id,
      'club_id': e.clubId,
      'event_id': e.eventId,
      if (e.observedAt != null) 'observed_at': iso(e.observedAt),
      'source': e.source,
      'tag': e.tag,
      'wind_speed_kts': e.windSpeedKts,
      'wind_gust_kts': e.windGustKts,
      'wind_direction_deg': e.windDirectionDeg,
      'wind_direction_label': e.windDirectionLabel,
      'temperature_f': e.temperatureF,
      'humidity': e.humidity,
      'pressure_mb': e.pressureMb,
      'visibility': e.visibility,
      'sea_state': e.seaState,
      'precipitation': e.precipitation,
      'forecast_summary': e.forecastSummary,
      'notes': e.notes,
      'logged_by': e.loggedBy ?? uid,
    }),
  );

  @override
  Future<void> deleteEntry(String entryId) =>
      db.from('weather_entries').delete().eq('id', entryId);

  @override
  Stream<List<WeatherAlert>> watchAlerts(String clubId, {String? eventId}) =>
      streamWhere(
        'weather_alerts',
        'club_id',
        clubId,
        orderBy: 'created_at',
        ascending: false,
      ).map(
        (rows) => rows
            .map(
              (r) => WeatherAlert(
                id: r['id'] as String,
                clubId: r['club_id'] as String,
                message: r['message'] as String? ?? '',
                eventId: r['event_id'] as String?,
                type: r['type'] as String? ?? 'general',
                sent: r['sent'] as bool? ?? false,
                createdAt: ts(r['created_at']),
              ),
            )
            .where((a) => eventId == null || a.eventId == eventId)
            .toList(),
      );

  @override
  Future<String> addAlert(WeatherAlert a) async {
    final res = await db
        .from('weather_alerts')
        .insert({
          'club_id': a.clubId,
          'event_id': a.eventId,
          'type': a.type,
          'message': a.message,
          'created_by': uid,
        })
        .select('id')
        .single();
    return res['id'] as String;
  }
}

// ------------------------------------------------- profiles, audit, tokens

UserProfile _profileFromRow(Row r) => UserProfile(
  clubId: r['club_id'] as String,
  userId: r['user_id'] as String,
  displayName: r['display_name'] as String? ?? '',
  appRole: r['app_role'] as String?,
  boatId: r['boat_id'] as String?,
  boatLabel: r['boat_label'] as String?,
  sailNumber: r['sail_number'] as String?,
  boatPosition: r['boat_position'] as String?,
  updatedAt: ts(r['updated_at']),
);

class SupabaseProfileRepository extends SupabaseRepo
    implements ProfileRepository {
  SupabaseProfileRepository(super.db);

  static const _pk = ['club_id', 'user_id'];

  @override
  Stream<UserProfile?> watchMyProfile(String clubId) =>
      streamWhere('user_profiles', 'user_id', uid, primaryKey: _pk).map(
        (rows) => rows
            .where((r) => r['club_id'] == clubId)
            .map(_profileFromRow)
            .firstOrNull,
      );

  @override
  Stream<List<UserProfile>> watchProfiles(String clubId, {String? boatId}) =>
      (boatId == null
              ? streamWhere('user_profiles', 'club_id', clubId, primaryKey: _pk)
              : streamWhere(
                  'user_profiles',
                  'boat_id',
                  boatId,
                  primaryKey: _pk,
                ))
          .map(
            (rows) => rows
                .where((r) => r['club_id'] == clubId)
                .map(_profileFromRow)
                .toList(),
          );

  @override
  Future<void> saveMyProfile(UserProfile p) => db.from('user_profiles').upsert({
    'club_id': p.clubId,
    'user_id': uid,
    'display_name': p.displayName,
    'app_role': p.appRole,
    'boat_id': p.boatId,
    'boat_label': p.boatLabel,
    'sail_number': p.sailNumber,
    'boat_position': p.boatPosition,
  });
}

class SupabaseAuditRepository extends SupabaseRepo implements AuditRepository {
  SupabaseAuditRepository(super.db);

  @override
  Future<void> log(AuditEntry e) => db.from('audit_logs').insert({
    'club_id': e.clubId,
    'user_id': db.auth.currentUser?.id,
    'user_name': e.userName,
    'action': e.action,
    'category': e.category,
    'entity_type': e.entityType,
    'entity_id': e.entityId,
    'details': e.details,
    'source': e.source,
  });

  @override
  Stream<List<AuditEntry>> watchLog(String clubId, {int limit = 200}) =>
      streamWhere(
        'audit_logs',
        'club_id',
        clubId,
        orderBy: 'created_at',
        ascending: false,
        limit: limit,
      ).map(
        (rows) => rows
            .map(
              (r) => AuditEntry(
                id: integer(r['id']),
                clubId: r['club_id'] as String,
                action: r['action'] as String? ?? '',
                userId: r['user_id'] as String?,
                userName: r['user_name'] as String? ?? '',
                category: r['category'] as String?,
                entityType: r['entity_type'] as String?,
                entityId: r['entity_id'] as String?,
                details: jsonMap(r['details']),
                source: r['source'] as String? ?? 'app',
                createdAt: ts(r['created_at']),
              ),
            )
            .toList(),
      );
}

class SupabasePushTokenRepository extends SupabaseRepo
    implements PushTokenRepository {
  SupabasePushTokenRepository(super.db);

  @override
  Future<void> registerToken(
    String token, {
    String? clubId,
    String? platform,
  }) => db.from('push_tokens').upsert({
    'token': token,
    'user_id': uid,
    'club_id': clubId,
    'platform': platform,
  });

  @override
  Future<void> removeToken(String token) =>
      db.from('push_tokens').delete().eq('token', token);
}
