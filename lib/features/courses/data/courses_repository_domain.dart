import 'package:raceday_domain/data.dart' as d;

import '../domain/courses_repository.dart';
import 'models/course_config.dart';
import 'models/fleet_broadcast.dart';
import 'models/mark.dart';
import 'models/mark_distance.dart';

/// CoursesRepository over the backend-neutral domain repositories (Supabase
/// today). The app's course models refer to marks and wind groups by code
/// ("X", "S_SW"); Postgres stores ids, so this adapter keeps the club's
/// marks and wind groups to translate both ways.
class DomainCoursesRepository extends CoursesRepository {
  DomainCoursesRepository({
    required this.clubId,
    required this.courses,
    required this.events,
    required this.broadcasts,
  });

  final String clubId;
  final d.CourseRepository courses;
  final d.RaceEventRepository events;
  final d.BroadcastRepository broadcasts;

  List<d.Mark>? _marks;
  List<d.WindGroup>? _winds;

  Future<List<d.Mark>> _allMarks() async =>
      _marks ??= await courses.watchMarks(clubId).first;
  Future<List<d.WindGroup>> _allWinds() async =>
      _winds ??= await courses.watchWindGroups(clubId).first;

  // ── mapping ──────────────────────────────────────────────────────────

  static Mark markFrom(d.Mark m) => Mark(
    id: m.code,
    name: m.name,
    type: m.type.name,
    code: m.code,
    latitude: m.latitude,
    longitude: m.longitude,
    description: m.description,
  );

  static CourseConfig courseFrom(
    d.Course c,
    List<d.Mark> marks,
    List<d.WindGroup> winds,
  ) {
    final codeById = {for (final m in marks) m.id: m.code};
    final wind = winds.where((w) => w.id == c.windGroupId).firstOrNull;
    return CourseConfig(
      id: c.id,
      courseNumber: c.courseNumber,
      courseName: c.name,
      marks: [
        for (final l in c.legs)
          CourseMark(
            markId: l.markCode,
            markName: l.markCode, // app shows the code ("X"), as seeded
            order: l.order,
            rounding: l.rounding == d.Rounding.starboard
                ? MarkRounding.starboard
                : MarkRounding.port,
            isStart: l.isStart,
            isFinish: l.isFinish,
          ),
      ],
      distanceNm: c.distanceNm,
      windDirectionBand: wind?.code ?? '',
      windDirMin: c.windDirMin ?? wind?.windFrom ?? 0,
      windDirMax: c.windDirMax ?? wind?.windTo ?? 0,
      finishLocation: c.finishType == d.FinishType.clubMark
          ? 'club_mark'
          : 'committee_boat',
      finishType: c.finishType.wire,
      finishMarkId: c.finishMarkId == null ? null : codeById[c.finishMarkId],
      canMultiply: c.canMultiply,
      requiresInflatable: c.requiresInflatable,
      inflatableType: c.inflatableType,
      isActive: c.isActive,
      notes: c.notes,
    );
  }

  static d.Course courseTo(
    String clubId,
    CourseConfig c,
    List<d.Mark> marks,
    List<d.WindGroup> winds,
  ) {
    final idByCode = {for (final m in marks) m.code: m.id};
    final wind = winds.where((w) => w.code == c.windDirectionBand).firstOrNull;
    return d.Course(
      id: c.id,
      clubId: clubId,
      courseNumber: c.courseNumber,
      name: c.courseName,
      windGroupId: wind?.id,
      windDirMin: c.windDirMin,
      windDirMax: c.windDirMax,
      distanceNm: c.distanceNm,
      legs: [
        for (final m in c.marks)
          d.CourseLeg(
            order: m.order,
            markCode: m.markId,
            rounding: m.rounding == MarkRounding.starboard
                ? d.Rounding.starboard
                : d.Rounding.port,
            isStart: m.isStart,
            isFinish: m.isFinish,
          ),
      ],
      finishType: d.FinishType.fromWire(c.finishType),
      finishMarkId: c.finishMarkId == null ? null : idByCode[c.finishMarkId],
      canMultiply: c.canMultiply,
      requiresInflatable: c.requiresInflatable,
      inflatableType: c.inflatableType,
      isActive: c.isActive,
      notes: c.notes,
    );
  }

  static String _snake(String camel) =>
      camel.replaceAllMapped(RegExp('[A-Z]'), (m) => '_${m[0]!.toLowerCase()}');

  static BroadcastType typeFrom(String wire) => BroadcastType.values.firstWhere(
    (t) => _snake(t.name) == wire,
    orElse: () => BroadcastType.general,
  );

  static String typeTo(BroadcastType t) => _snake(t.name);

  static FleetBroadcast broadcastFrom(d.FleetBroadcast b) => FleetBroadcast(
    id: b.id,
    eventId: b.eventId ?? '',
    sentBy: b.sentByName.isNotEmpty ? b.sentByName : (b.sentBy ?? ''),
    message: b.message,
    type: typeFrom(b.type),
    sentAt: b.sentAt ?? DateTime.now(),
    deliveryCount: b.deliveryCount,
    target: BroadcastTarget.values.firstWhere(
      (t) => t.name == b.target.name,
      orElse: () => BroadcastTarget.everyone,
    ),
    requiresAck: b.requiresAck,
    ackCount: b.ackCount,
  );

  // ── courses ──────────────────────────────────────────────────────────

  @override
  Stream<List<CourseConfig>> watchAllCourses() =>
      courses.watchCourses(clubId, activeOnly: false).asyncMap((l) async {
        final marks = await _allMarks();
        final winds = await _allWinds();
        return [for (final c in l) courseFrom(c, marks, winds)];
      });

  @override
  Future<CourseConfig?> getCourse(String id) async {
    final c = await courses.getCourse(id);
    return c == null
        ? null
        : courseFrom(c, await _allMarks(), await _allWinds());
  }

  @override
  Future<void> saveCourse(CourseConfig course) async {
    await courses.saveCourse(
      courseTo(clubId, course, await _allMarks(), await _allWinds()),
    );
  }

  @override
  Future<void> deleteCourse(String id) => courses.deleteCourse(id);

  // ── marks ────────────────────────────────────────────────────────────

  @override
  Future<List<Mark>> getMarks() async {
    _marks = null;
    return (await _allMarks()).map(markFrom).toList();
  }

  @override
  Stream<List<Mark>> watchMarks() => courses.watchMarks(clubId).map((l) {
    _marks = l;
    return l.map(markFrom).toList();
  });

  @override
  Future<void> saveMark(Mark mark) async {
    final code = mark.code ?? mark.id;
    final existing = (await _allMarks())
        .where((m) => m.code == code)
        .firstOrNull;
    await courses.saveMark(
      d.Mark(
        id: existing?.id ?? '',
        clubId: clubId,
        code: code,
        name: mark.name,
        type: d.MarkType.values.firstWhere(
          (t) => t.name == mark.type,
          orElse: () => d.MarkType.permanent,
        ),
        latitude: mark.latitude,
        longitude: mark.longitude,
        description: mark.description,
      ),
    );
    _marks = null;
  }

  @override
  Future<void> deleteMark(String id) async {
    final m = (await _allMarks()).where((m) => m.code == id || m.id == id);
    if (m.isEmpty) return;
    await courses.deleteMark(m.first.id);
    _marks = null;
  }

  @override
  Future<List<MarkDistance>> getMarkDistances() async {
    final codeById = {for (final m in await _allMarks()) m.id: m.code};
    return [
      for (final x in await courses.getMarkDistances(clubId))
        MarkDistance(
          fromMarkId: codeById[x.fromMarkId] ?? x.fromMarkId,
          toMarkId: codeById[x.toMarkId] ?? x.toMarkId,
          distanceNm: x.distanceNm,
          headingMagnetic: x.headingMagnetic,
        ),
    ];
  }

  // ── course selection ─────────────────────────────────────────────────

  @override
  Future<void> selectCourseForEvent(String eventId, String courseId) =>
      events.updateSession(eventId, courseId: courseId);

  @override
  Stream<String?> watchSelectedCourse(String eventId) =>
      events.watchEvent(eventId).map((e) => e?.courseId);

  // ── broadcasts ───────────────────────────────────────────────────────

  @override
  Future<void> sendBroadcast(FleetBroadcast broadcast) async {
    final eventId = broadcast.eventId.isEmpty ? null : broadcast.eventId;
    // A demo race's broadcasts are demo too, so the push trigger skips them
    // instead of notifying the whole club.
    final isDemo =
        eventId != null &&
        ((await events.watchEvent(eventId).first)?.isDemo ?? false);
    await broadcasts.sendBroadcast(
      d.FleetBroadcast(
        id: '',
        clubId: clubId,
        message: broadcast.message,
        eventId: eventId,
        isDemo: isDemo,
        sentByName: broadcast.sentBy,
        type: typeTo(broadcast.type),
        target: d.BroadcastTarget.values.firstWhere(
          (t) => t.name == broadcast.target.name,
          orElse: () => d.BroadcastTarget.everyone,
        ),
        requiresAck: broadcast.requiresAck,
      ),
    );
  }

  @override
  Stream<List<FleetBroadcast>> watchBroadcasts({String? eventId}) => broadcasts
      .watchBroadcasts(clubId, eventId: eventId)
      .map((l) => l.map(broadcastFrom).toList());
}
