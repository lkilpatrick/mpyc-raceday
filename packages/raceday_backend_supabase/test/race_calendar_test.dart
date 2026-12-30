import 'package:raceday_backend_supabase/raceday_backend_supabase.dart';
import 'package:raceday_backend_supabase/src/rows.dart';
import 'package:supabase/supabase.dart';
import 'package:test/test.dart';

class _Calendar extends SupabaseRaceEventRepository {
  _Calendar(super.db) : super(clock: () => DateTime(2027, 7, 18));

  @override
  Stream<List<Row>> streamWhere(
    String table,
    String column,
    Object value, {
    List<String> primaryKey = const ['id'],
    String? orderBy,
    bool ascending = true,
    int? limit,
  }) => Stream.value([
    for (final (name, day) in [
      ('Weekend FYI only', 17),
      ('Weekend (FYI ONLY)', 18),
      ('Club race', 18),
      ('Another race', 19),
    ])
      {
        'id': '$name-$day',
        'club_id': value,
        'name': name,
        'event_date': '2027-07-$day',
      },
  ]);
}

void main() {
  test(
    'FYI listings stay on the calendar and never take over race day',
    () async {
      final client = SupabaseClient('https://example.invalid', 'test');
      addTearDown(client.dispose);
      final repo = _Calendar(client);
      expect(await repo.watchEvents('club').first, hasLength(4));
      final today = await repo.watchTodaysEvents('club').first;
      expect(today.single.name, 'Club race');
    },
  );
}
