// Row <-> model mapping helpers. Postgres columns are snake_case; models
// are plain Dart. Keep all column names in this package.

typedef Row = Map<String, dynamic>;

/// Postgres `timestamptz` -> local DateTime, so screens that format it show
/// the device's clock time rather than UTC. [iso] converts back to UTC.
DateTime? ts(Object? v) =>
    v == null ? null : DateTime.parse(v as String).toLocal();

String? iso(DateTime? d) => d?.toUtc().toIso8601String();

/// Postgres `date` -> local midnight DateTime.
DateTime? date(Object? v) {
  if (v == null) return null;
  final p = (v as String).split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

String? dateStr(DateTime? d) => d == null
    ? null
    : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Postgres `time` ("18:30:00") -> minutes after midnight.
int? timeMin(Object? v) {
  if (v == null) return null;
  final p = (v as String).split(':');
  return int.parse(p[0]) * 60 + int.parse(p[1]);
}

String? timeStr(int? minutes) => minutes == null
    ? null
    : '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}:00';

double? dbl(Object? v) =>
    v == null ? null : (v is num ? v.toDouble() : double.parse(v.toString()));

int? integer(Object? v) =>
    v == null ? null : (v is num ? v.toInt() : int.parse(v.toString()));

List<String> strList(Object? v) =>
    v == null ? const [] : (v as List).map((e) => e.toString()).toList();

Map<String, Object?> jsonMap(Object? v) =>
    v == null ? const {} : Map<String, Object?>.from(v as Map);

/// Drops null-valued `id` so inserts get a server default, and keeps
/// everything else (including explicit nulls) for updates.
Row withoutEmptyId(Row r) {
  final id = r['id'];
  if (id == null || (id is String && id.isEmpty)) r.remove('id');
  return r;
}
