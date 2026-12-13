import 'package:raceday_domain/data.dart';
import 'package:supabase/supabase.dart';

import 'mappers.dart';
import 'rows.dart';

/// Base with shared helpers. Every repository takes the same client.
abstract class SupabaseRepo {
  SupabaseRepo(this.db);
  final SupabaseClient db;

  String get uid {
    final id = db.auth.currentUser?.id;
    if (id == null) throw StateError('Not signed in');
    return id;
  }

  /// Insert or update by primary key and return the row's id.
  Future<String> upsertReturningId(
    String table,
    Row row, {
    String? onConflict,
  }) async {
    final res = await db
        .from(table)
        .upsert(row, onConflict: onConflict)
        .select('id')
        .single();
    return res['id'] as String;
  }

  /// Realtime stream of a table filtered to one column value.
  Stream<List<Row>> streamWhere(
    String table,
    String column,
    Object value, {
    List<String> primaryKey = const ['id'],
    String? orderBy,
    bool ascending = true,
    int? limit,
  }) {
    final q = db.from(table).stream(primaryKey: primaryKey).eq(column, value);
    final s = orderBy == null ? q : q.order(orderBy, ascending: ascending);
    return (limit == null ? s : s.limit(limit)).map((rows) => rows.cast<Row>());
  }
}

class SupabaseClubRepository extends SupabaseRepo implements ClubRepository {
  SupabaseClubRepository(super.db);

  @override
  Future<Club?> getClub(String clubId) async {
    final r = await db.from('clubs').select().eq('id', clubId).maybeSingle();
    return r == null ? null : clubFromRow(r);
  }

  @override
  Future<Club?> getClubBySlug(String slug) async {
    final r = await db.from('clubs').select().eq('slug', slug).maybeSingle();
    return r == null ? null : clubFromRow(r);
  }

  @override
  Future<List<ClubMembership>> myMemberships() async {
    final rows = await db.rpc('my_memberships') as List;
    final me = db.auth.currentUser?.id ?? '';
    return rows
        .cast<Row>()
        .map(
          (r) => ClubMembership(
            clubId: r['club_id'] as String,
            userId: me,
            roles: rolesFrom(r['roles']),
            clubSlug: r['slug'] as String?,
            clubName: r['name'] as String?,
          ),
        )
        .toList();
  }

  @override
  Future<String> joinAsViewer(String clubSlug) async =>
      await db.rpc('join_club_as_viewer', params: {'p_slug': clubSlug})
          as String;

  @override
  Stream<List<ClubMembership>> watchMemberships(String clubId) =>
      streamWhere(
        'club_memberships',
        'club_id',
        clubId,
        primaryKey: const ['club_id', 'user_id'],
      ).map(
        (rows) => rows
            .map(
              (r) => ClubMembership(
                clubId: r['club_id'] as String,
                userId: r['user_id'] as String,
                roles: rolesFrom(r['roles']),
              ),
            )
            .toList(),
      );

  @override
  Future<void> setRoles(
    String clubId,
    String userId,
    Set<AppRole> roles,
  ) async {
    await db.rpc('assign_club_roles', params: {
      'p_club': clubId,
      'p_user': userId,
      'p_roles': rolesTo(roles),
    });
  }

  @override
  Future<Map<String, Object?>?> getSetting(String clubId, String key) async {
    final r = await db
        .from('club_settings')
        .select('value')
        .eq('club_id', clubId)
        .eq('key', key)
        .maybeSingle();
    return r == null ? null : jsonMap(r['value']);
  }

  @override
  Stream<Map<String, Object?>?> watchSetting(String clubId, String key) =>
      streamWhere(
        'club_settings',
        'club_id',
        clubId,
        primaryKey: const ['club_id', 'key'],
      ).map((rows) {
        final r = rows.where((r) => r['key'] == key).firstOrNull;
        return r == null ? null : jsonMap(r['value']);
      });

  @override
  Future<void> setSetting(
    String clubId,
    String key,
    Map<String, Object?> value,
  ) async {
    await db.from('club_settings').upsert({
      'club_id': clubId,
      'key': key,
      'value': value,
      'updated_by': uid,
    });
  }

  @override
  Future<Map<String, Object?>?> getIntegrationConfig(
    String clubId,
    String provider,
  ) async {
    final r = await db
        .from('club_integrations')
        .select('config')
        .eq('club_id', clubId)
        .eq('provider', provider)
        .maybeSingle();
    return r == null ? null : jsonMap(r['config']);
  }

  @override
  Future<void> setIntegrationConfig(
    String clubId,
    String provider,
    Map<String, Object?> config,
  ) async {
    await db.from('club_integrations').upsert({
      'club_id': clubId,
      'provider': provider,
      'config': config,
    });
  }

  @override
  Future<void> setIntegrationSecret(
    String clubId,
    String provider,
    String secret,
  ) async {
    await db.rpc(
      'set_club_integration_secret',
      params: {'p_club': clubId, 'p_provider': provider, 'p_secret': secret},
    );
  }
}

class SupabaseMemberRepository extends SupabaseRepo
    implements MemberRepository {
  SupabaseMemberRepository(super.db);

  @override
  Stream<List<Member>> watchMembers(String clubId, {bool activeOnly = false}) =>
      streamWhere('members', 'club_id', clubId, orderBy: 'last_name').map(
        (rows) => rows
            .map(memberFromRow)
            .where((m) => !activeOnly || m.isActive)
            .toList(),
      );

  @override
  Future<Member?> getMember(String memberId) async {
    final r = await db
        .from('members')
        .select()
        .eq('id', memberId)
        .maybeSingle();
    return r == null ? null : memberFromRow(r);
  }

  @override
  Stream<Member?> watchMyMember(String clubId) =>
      streamWhere('members', 'user_id', uid).map(
        (rows) => rows
            .map(memberFromRow)
            .where((m) => m.clubId == clubId)
            .firstOrNull,
      );

  @override
  Future<void> updateMyProfile(
    String clubId,
    MemberProfileUpdate update,
  ) async {
    final row = memberProfileToRow(update);
    if (row.isEmpty) return;
    await db
        .from('members')
        .update(row)
        .eq('club_id', clubId)
        .eq('user_id', uid);
  }

  @override
  Future<String> saveMember(Member member) =>
      upsertReturningId('members', memberToRow(member));

  @override
  Future<void> deleteMember(String memberId) =>
      db.from('members').delete().eq('id', memberId);
}

class SupabaseBoatRepository extends SupabaseRepo implements BoatRepository {
  SupabaseBoatRepository(super.db);

  @override
  Stream<List<Boat>> watchBoats(String clubId, {bool activeOnly = true}) =>
      streamWhere('boats', 'club_id', clubId, orderBy: 'sail_number').map(
        (rows) => rows
            .map(boatFromRow)
            .where((b) => !activeOnly || b.isActive)
            .toList(),
      );

  @override
  Future<Boat?> getBoat(String boatId) async {
    final r = await db.from('boats').select().eq('id', boatId).maybeSingle();
    return r == null ? null : boatFromRow(r);
  }

  @override
  Future<Boat?> findBySailNumber(String clubId, String sailNumber) async {
    final r = await db
        .from('boats')
        .select()
        .eq('club_id', clubId)
        .eq('sail_number', sailNumber)
        .maybeSingle();
    return r == null ? null : boatFromRow(r);
  }

  @override
  Future<String> saveBoat(Boat boat) =>
      upsertReturningId('boats', boatToRow(boat));

  @override
  Future<void> deleteBoat(String boatId) =>
      db.from('boats').delete().eq('id', boatId);

  @override
  Stream<List<Fleet>> watchFleets(String clubId) => streamWhere(
    'fleets',
    'club_id',
    clubId,
    orderBy: 'sort_order',
  ).map((rows) => rows.map(fleetFromRow).toList());

  @override
  Future<String> saveFleet(Fleet fleet) =>
      upsertReturningId('fleets', fleetToRow(fleet));

  @override
  Future<void> deleteFleet(String fleetId) =>
      db.from('fleets').delete().eq('id', fleetId);

  @override
  Stream<List<HandicapRating>> watchHandicapRatings(String clubId) =>
      streamWhere(
        'handicap_ratings',
        'club_id',
        clubId,
      ).map((rows) => rows.map(handicapFromRow).toList());

  @override
  Future<void> saveHandicapRating(HandicapRating rating) async {
    await db
        .from('handicap_ratings')
        .upsert(
          handicapToRow(rating),
          onConflict: 'club_id,system,sail_number',
        );
  }
}

class SupabaseCourseRepository extends SupabaseRepo
    implements CourseRepository {
  SupabaseCourseRepository(super.db);

  @override
  Stream<List<Mark>> watchMarks(String clubId) => streamWhere(
    'marks',
    'club_id',
    clubId,
    orderBy: 'code',
  ).map((rows) => rows.map(markFromRow).toList());

  @override
  Future<String> saveMark(Mark mark) =>
      upsertReturningId('marks', markToRow(mark));

  @override
  Future<void> deleteMark(String markId) =>
      db.from('marks').delete().eq('id', markId);

  @override
  Future<List<MarkDistance>> getMarkDistances(String clubId) async {
    final rows = await db.from('mark_distances').select().eq('club_id', clubId);
    return rows.map(markDistanceFromRow).toList();
  }

  @override
  Future<void> saveMarkDistance(String clubId, MarkDistance d) async {
    await db.from('mark_distances').upsert({
      'club_id': clubId,
      'from_mark_id': d.fromMarkId,
      'to_mark_id': d.toMarkId,
      'distance_nm': d.distanceNm,
      'heading_magnetic': d.headingMagnetic,
    }, onConflict: 'from_mark_id,to_mark_id');
  }

  @override
  Stream<List<WindGroup>> watchWindGroups(String clubId) => streamWhere(
    'wind_groups',
    'club_id',
    clubId,
    orderBy: 'sort_order',
  ).map((rows) => rows.map(windGroupFromRow).toList());

  @override
  Stream<List<Course>> watchCourses(String clubId, {bool activeOnly = true}) =>
      streamWhere('courses', 'club_id', clubId, orderBy: 'sort_order').map(
        (rows) => rows
            .map(courseFromRow)
            .where((c) => !activeOnly || c.isActive)
            .toList(),
      );

  @override
  Future<Course?> getCourse(String courseId) async {
    final r = await db
        .from('courses')
        .select()
        .eq('id', courseId)
        .maybeSingle();
    return r == null ? null : courseFromRow(r);
  }

  @override
  Future<String> saveCourse(Course course) =>
      upsertReturningId('courses', courseToRow(course));

  @override
  Future<void> deleteCourse(String courseId) =>
      db.from('courses').delete().eq('id', courseId);
}
