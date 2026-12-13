import 'dart:async';

import 'package:raceday_domain/data.dart';
import 'package:supabase/supabase.dart';

import 'repositories_core.dart';
import 'rows.dart';

// ── broadcasts & chat ──────────────────────────────────────────────────
class SupabaseBroadcastRepository extends SupabaseRepo
    implements BroadcastRepository {
  SupabaseBroadcastRepository(super.db);

  static FleetBroadcast _b(Row r, Map<String, int> acks) => FleetBroadcast(
    id: r['id'] as String,
    clubId: r['club_id'] as String,
    message: r['message'] as String,
    eventId: r['event_id'] as String?,
    sentBy: r['sent_by'] as String?,
    sentByName: r['sent_by_name'] as String? ?? '',
    type: r['type'] as String? ?? 'general',
    target: BroadcastTarget.fromWire(r['target'] as String?),
    requiresAck: r['requires_ack'] as bool? ?? false,
    deliveryCount: integer(r['delivery_count']) ?? 0,
    ackCount: acks[r['id']] ?? 0,
    sentAt: ts(r['sent_at']),
    isDemo: r['is_demo'] as bool? ?? false,
  );

  @override
  Stream<List<FleetBroadcast>> watchBroadcasts(
    String clubId, {
    String? eventId,
    int limit = 50,
  }) {
    final base = eventId != null
        ? streamWhere(
            'fleet_broadcasts',
            'event_id',
            eventId,
            orderBy: 'sent_at',
            ascending: false,
            limit: limit,
          )
        : streamWhere(
            'fleet_broadcasts',
            'club_id',
            clubId,
            orderBy: 'sent_at',
            ascending: false,
            limit: limit,
          );
    // Ack counts come from a second stream on broadcast_acks for the club.
    final acks =
        streamWhere(
          'broadcast_acks',
          'club_id',
          clubId,
          primaryKey: const ['broadcast_id', 'user_id'],
        ).map((rows) {
          final m = <String, int>{};
          for (final r in rows) {
            m.update(
              r['broadcast_id'] as String,
              (v) => v + 1,
              ifAbsent: () => 1,
            );
          }
          return m;
        });
    return _combine(
      base,
      acks,
      (rows, a) => rows.map((r) => _b(r, a)).toList(),
    );
  }

  @override
  Future<String> sendBroadcast(FleetBroadcast b) => upsertReturningId(
    'fleet_broadcasts',
    withoutEmptyId({
      'id': b.id,
      'club_id': b.clubId,
      'event_id': b.eventId,
      'sent_by': uid,
      'sent_by_name': b.sentByName,
      'type': b.type,
      'message': b.message,
      'target': b.target.wire,
      'requires_ack': b.requiresAck,
      'delivery_count': b.deliveryCount,
      'is_demo': b.isDemo,
    }),
  );

  @override
  Future<void> deleteBroadcast(String broadcastId) =>
      db.from('fleet_broadcasts').delete().eq('id', broadcastId);

  @override
  Future<void> acknowledge(String clubId, String broadcastId) async {
    await db.from('broadcast_acks').upsert({
      'broadcast_id': broadcastId,
      'user_id': uid,
      'club_id': clubId,
    });
  }

  @override
  Stream<Set<String>> watchMyAcks(String clubId) =>
      streamWhere(
        'broadcast_acks',
        'user_id',
        uid,
        primaryKey: const ['broadcast_id', 'user_id'],
      ).map(
        (rows) => rows
            .where((r) => r['club_id'] == clubId)
            .map((r) => r['broadcast_id'] as String)
            .toSet(),
      );

  static FleetNotification _n(Row r) => FleetNotification(
    id: r['id'] as String,
    clubId: r['club_id'] as String,
    type: r['type'] as String,
    eventId: r['event_id'] as String?,
    boatId: r['boat_id'] as String?,
    sailNumber: r['sail_number'] as String?,
    boatName: r['boat_name'] as String?,
    userId: r['user_id'] as String?,
    message: r['message'] as String? ?? '',
    readAt: ts(r['read_at']),
    createdAt: ts(r['created_at']),
  );

  @override
  Stream<List<FleetNotification>> watchNotifications(
    String clubId, {
    String? eventId,
  }) =>
      (eventId != null
              ? streamWhere(
                  'fleet_notifications',
                  'event_id',
                  eventId,
                  orderBy: 'created_at',
                  ascending: false,
                )
              : streamWhere(
                  'fleet_notifications',
                  'club_id',
                  clubId,
                  orderBy: 'created_at',
                  ascending: false,
                ))
          .map((rows) => rows.map(_n).toList());

  @override
  Future<String> addNotification(FleetNotification n) => upsertReturningId(
    'fleet_notifications',
    withoutEmptyId({
      'id': n.id,
      'club_id': n.clubId,
      'event_id': n.eventId,
      'type': n.type,
      'boat_id': n.boatId,
      'sail_number': n.sailNumber,
      'boat_name': n.boatName,
      'user_id': n.userId,
      'message': n.message,
    }),
  );

  @override
  Future<void> markNotificationRead(String notificationId) async {
    await db
        .from('fleet_notifications')
        .update({'read_at': iso(DateTime.now())})
        .eq('id', notificationId);
  }
}

class SupabaseChatRepository extends SupabaseRepo implements ChatRepository {
  SupabaseChatRepository(super.db);

  @override
  Stream<List<ChatMessage>> watchBoatChat(String boatId, {int limit = 100}) =>
      streamWhere(
        'chat_messages',
        'boat_id',
        boatId,
        orderBy: 'created_at',
        ascending: false,
        limit: limit,
      ).map(
        (rows) => rows
            .map(
              (r) => ChatMessage(
                id: r['id'] as String,
                boatId: r['boat_id'] as String,
                text: r['text'] as String,
                authorId: r['author_id'] as String?,
                authorName: r['author_name'] as String? ?? '',
                createdAt: ts(r['created_at']),
              ),
            )
            .toList(),
      );

  @override
  Future<void> send(
    String clubId,
    String boatId,
    String text, {
    required String authorName,
  }) async {
    await db.from('chat_messages').insert({
      'club_id': clubId,
      'boat_id': boatId,
      'text': text,
      'author_id': uid,
      'author_name': authorName,
    });
  }

  @override
  Future<void> delete(String messageId) =>
      db.from('chat_messages').delete().eq('id', messageId);
}

// ── tracking ───────────────────────────────────────────────────────────
class SupabaseTrackingRepository extends SupabaseRepo
    implements TrackingRepository {
  SupabaseTrackingRepository(super.db);

  final Map<String, RealtimeChannel> _channels = {};

  /// Private Broadcast channel per event. Realtime Authorization (RLS on
  /// realtime.messages, migration viewer_mode) lets participants send and
  /// only race committee receive.
  RealtimeChannel _open(String eventId) => db.channel(
    'race:$eventId:positions',
    opts: const RealtimeChannelConfig(private: true),
  );

  /// Publishing channel per event, subscribed once on first use.
  RealtimeChannel _channel(String eventId) =>
      _channels.putIfAbsent(eventId, () => _open(eventId)..subscribe());

  /// A position sent on the race channel. Realtime hands the callback the
  /// whole message ({event, type, payload}), with the row under 'payload'.
  /// Returns null for a message that is not a position.
  static LivePosition? positionFromBroadcast(Map<String, dynamic> message) {
    final inner = message['payload'];
    final row = inner is Map ? Map<String, dynamic>.from(inner) : message;
    if (row['event_id'] is! String || row['boat_key'] is! String) return null;
    if (row['lat'] == null || row['lon'] == null) return null;
    return _p(row);
  }

  static LivePosition _p(Row r) => LivePosition(
    eventId: r['event_id'] as String,
    boatKey: r['boat_key'] as String,
    lat: dbl(r['lat'])!,
    lon: dbl(r['lon'])!,
    boatId: r['boat_id'] as String?,
    userId: r['user_id'] as String?,
    sailNumber: r['sail_number'] as String? ?? '',
    boatName: r['boat_name'] as String? ?? '',
    speedKts: dbl(r['speed_kts']),
    heading: dbl(r['heading']),
    accuracyM: dbl(r['accuracy_m']),
    source: r['source'] as String? ?? 'phone',
    status: r['status'] as String? ?? 'racing',
    pointCount: integer(r['point_count']) ?? 0,
    finishedAt: ts(r['finished_at']),
    updatedAt: ts(r['updated_at']),
  );

  static Row _row(String clubId, LivePosition p) => {
    'club_id': clubId,
    'event_id': p.eventId,
    'boat_key': p.boatKey,
    'boat_id': p.boatId,
    'user_id': p.userId,
    'sail_number': p.sailNumber,
    'boat_name': p.boatName,
    'lat': p.lat,
    'lon': p.lon,
    'speed_kts': p.speedKts,
    'heading': p.heading,
    'accuracy_m': p.accuracyM,
    'source': p.source,
    'status': p.status,
    'point_count': p.pointCount,
    'finished_at': iso(p.finishedAt),
    'updated_at': iso(p.updatedAt ?? DateTime.now()),
  };

  /// Stored latest positions merged with live Broadcast messages.
  @override
  Stream<List<LivePosition>> watchFleetPositions(
    String clubId,
    String eventId,
  ) {
    final latest = <String, LivePosition>{};
    late final StreamController<List<LivePosition>> out;
    StreamSubscription<List<Row>>? sub;
    RealtimeChannel? ch;
    void emit() => out.add(latest.values.toList());
    out = StreamController<List<LivePosition>>(
      onListen: () {
        sub =
            streamWhere(
              'live_positions',
              'event_id',
              eventId,
              primaryKey: const ['event_id', 'boat_key'],
            ).listen((rows) {
              for (final r in rows) {
                final p = _p(r);
                final cur = latest[p.boatKey];
                if (cur == null ||
                    (cur.updatedAt ?? DateTime(0)).isBefore(
                      p.updatedAt ?? DateTime(0),
                    )) {
                  latest[p.boatKey] = p;
                }
              }
              emit();
            }, onError: out.addError);
        ch = _open(eventId)
          ..onBroadcast(
            event: 'pos',
            callback: (message) {
              final p = positionFromBroadcast(message);
              if (p == null) return;
              latest[p.boatKey] = p;
              emit();
            },
          )
          ..subscribe();
      },
      onCancel: () async {
        await sub?.cancel();
        if (ch != null) await db.removeChannel(ch!);
      },
    );
    return out.stream;
  }

  @override
  Stream<List<LivePosition>> watchDelayedPositions(
    String eventId, {
    Duration every = const Duration(seconds: 10),
  }) async* {
    while (true) {
      final rows =
          await db.rpc('delayed_positions', params: {'p_event': eventId})
              as List;
      yield rows
          .cast<Row>()
          .map(
            (r) => LivePosition(
              eventId: eventId,
              boatKey: r['boat_key'] as String,
              lat: dbl(r['lat'])!,
              lon: dbl(r['lon'])!,
              boatId: r['boat_id'] as String?,
              sailNumber: r['sail_number'] as String? ?? '',
              boatName: r['boat_name'] as String? ?? '',
              speedKts: dbl(r['speed_kts']),
              heading: dbl(r['heading']),
              updatedAt: ts(r['recorded_at']),
            ),
          )
          .toList();
      await Future<void>.delayed(every);
    }
  }

  @override
  Future<void> publishLive(String clubId, LivePosition position) async {
    final ch = _channel(position.eventId);
    await ch.sendBroadcastMessage(
      event: 'pos',
      payload: _row(clubId, position),
    );
  }

  @override
  Future<void> uploadBatch(
    String clubId,
    String eventId,
    String boatKey,
    List<TrackPoint> points, {
    String? boatId,
    String sailNumber = '',
    String boatName = '',
  }) async {
    if (points.isEmpty) return;
    final me = uid;
    await db.from('track_points').insert([
      for (final p in points)
        {
          'club_id': clubId,
          'event_id': eventId,
          'boat_key': boatKey,
          'user_id': me,
          'recorded_at': iso(p.recordedAt),
          'lat': p.lat,
          'lon': p.lon,
          'speed_kts': p.speedKts,
          'heading': p.heading,
          'accuracy_m': p.accuracyM,
        },
    ]);
    final last = points.last;
    await db
        .from('live_positions')
        .upsert(
          _row(
            clubId,
            LivePosition(
              eventId: eventId,
              boatKey: boatKey,
              lat: last.lat,
              lon: last.lon,
              boatId: boatId,
              userId: me,
              sailNumber: sailNumber,
              boatName: boatName,
              speedKts: last.speedKts,
              heading: last.heading,
              accuracyM: last.accuracyM,
              updatedAt: last.recordedAt,
            ),
          ),
        );
  }

  @override
  Future<List<TrackPoint>> getTrack(
    String eventId,
    String boatKey, {
    DateTime? until,
  }) async {
    var q = db
        .from('track_points')
        .select()
        .eq('event_id', eventId)
        .eq('boat_key', boatKey);
    if (until != null) q = q.lte('recorded_at', iso(until)!);
    const pageSize = 500;
    final points = <TrackPoint>[];
    for (var offset = 0; ; offset += pageSize) {
      final rows = await q
          .order('recorded_at', ascending: true)
          .order('id', ascending: true)
          .range(offset, offset + pageSize - 1);
      points.addAll(
        rows.map(
          (r) => TrackPoint(
            lat: dbl(r['lat'])!,
            lon: dbl(r['lon'])!,
            recordedAt: ts(r['recorded_at'])!,
            speedKts: dbl(r['speed_kts']),
            heading: dbl(r['heading']),
            accuracyM: dbl(r['accuracy_m']),
          ),
        ),
      );
      if (rows.length < pageSize) return points;
    }
  }

  @override
  Future<List<RaceTrackSummary>> getTracks(String eventId) async {
    final rows = await db.from('race_tracks').select().eq('event_id', eventId);
    return rows
        .map(
          (r) => RaceTrackSummary(
            id: r['id'] as String,
            eventId: r['event_id'] as String,
            boatKey: r['boat_key'] as String,
            userId: r['user_id'] as String?,
            courseId: r['course_id'] as String?,
            boatName: r['boat_name'] as String?,
            sailNumber: r['sail_number'] as String?,
            boatClass: r['boat_class'] as String?,
            startedAt: ts(r['started_at']),
            finishedAt: ts(r['finished_at']),
            distanceNm: dbl(r['distance_nm']),
            maxSpeedKts: dbl(r['max_speed_kts']),
            avgSpeedKts: dbl(r['avg_speed_kts']),
            pointCount: integer(r['point_count']) ?? 0,
          ),
        )
        .toList();
  }

  @override
  Future<void> saveTrackSummary(String clubId, RaceTrackSummary s) async {
    await db.from('race_tracks').upsert({
      'club_id': clubId,
      'event_id': s.eventId,
      'boat_key': s.boatKey,
      'user_id': s.userId ?? uid,
      'course_id': s.courseId,
      'boat_name': s.boatName,
      'sail_number': s.sailNumber,
      'boat_class': s.boatClass,
      'started_at': iso(s.startedAt),
      'finished_at': iso(s.finishedAt),
      'distance_nm': s.distanceNm,
      'max_speed_kts': s.maxSpeedKts,
      'avg_speed_kts': s.avgSpeedKts,
      'point_count': s.pointCount,
    }, onConflict: 'event_id,boat_key');
  }
}

// ── helpers ────────────────────────────────────────────────────────────
Stream<R> _combine<A, B, R>(Stream<A> a, Stream<B> b, R Function(A, B) f) {
  late StreamController<R> c;
  A? la;
  B? lb;
  var ha = false, hb = false;
  StreamSubscription<A>? sa;
  StreamSubscription<B>? sb;
  void push() {
    if (ha && hb) c.add(f(la as A, lb as B));
  }

  c = StreamController<R>(
    onListen: () {
      sa = a.listen((v) {
        la = v;
        ha = true;
        push();
      }, onError: c.addError);
      sb = b.listen((v) {
        lb = v;
        hb = true;
        push();
      }, onError: c.addError);
    },
    onCancel: () async {
      await sa?.cancel();
      await sb?.cancel();
    },
  );
  return c.stream;
}
