import 'package:raceday_domain/data.dart' as d;
import 'package:raceday_domain/raceday_domain.dart' show ScoreCode;

import '../domain/timing_repository.dart';
import 'models/timing_models.dart';

/// TimingRepository over the backend-neutral domain repositories (Supabase
/// today). Lets the timing screens and controllers run on Postgres without
/// changing their models; the models themselves fold into raceday_domain
/// later in Phase 3.
class DomainTimingRepository extends TimingRepository {
  DomainTimingRepository({
    required this.clubId,
    required this.starts,
    required this.finishes,
    required this.boats,
  });

  final String clubId;
  final d.RaceStartRepository starts;
  final d.FinishRecordRepository finishes;
  final d.BoatRepository boats;

  // ── mapping ──────────────────────────────────────────────────────────

  static RaceStart _start(d.RaceStart s) => RaceStart(
    id: s.id,
    eventId: s.eventId,
    raceNumber: s.raceNumber,
    className: s.className,
    warningSignalTime: s.warningSignalAt,
    prepSignalTime: s.prepSignalAt,
    startTime: s.startAt,
    isGeneralRecall: s.isGeneralRecall,
    isPostponed: s.isPostponed,
    isAbandoned: s.isAbandoned,
    notes: s.notes,
  );

  d.RaceStart _toStart(RaceStart s) => d.RaceStart(
    id: s.id,
    clubId: clubId,
    eventId: s.eventId,
    raceNumber: s.raceNumber,
    className: s.className,
    warningSignalAt: s.warningSignalTime,
    prepSignalAt: s.prepSignalTime,
    startAt: s.startTime,
    isGeneralRecall: s.isGeneralRecall,
    isPostponed: s.isPostponed,
    isAbandoned: s.isAbandoned,
    notes: s.notes,
  );

  static LetterScore letterFrom(ScoreCode c) => switch (c) {
    ScoreCode.finished => LetterScore.finished,
    ScoreCode.dns || ScoreCode.dnc => LetterScore.dns,
    ScoreCode.ocs || ScoreCode.ufd || ScoreCode.bfd => LetterScore.ocs,
    ScoreCode.dsq || ScoreCode.dne => LetterScore.dsq,
    ScoreCode.ret => LetterScore.ret,
    ScoreCode.raf => LetterScore.raf,
    _ => LetterScore.dnf,
  };

  static ScoreCode codeFrom(LetterScore l) => switch (l) {
    LetterScore.finished => ScoreCode.finished,
    LetterScore.dns => ScoreCode.dns,
    LetterScore.dnf => ScoreCode.dnf,
    LetterScore.dsq => ScoreCode.dsq,
    LetterScore.ocs => ScoreCode.ocs,
    LetterScore.raf => ScoreCode.raf,
    LetterScore.ret => ScoreCode.ret,
  };

  static FinishRecord _finish(d.FinishRecord f) => FinishRecord(
    id: f.id,
    raceStartId: f.raceStartId ?? '',
    boatCheckinId: f.boatCheckinId,
    sailNumber: f.sailNumber,
    boatName: f.boatName,
    finishTimestamp: f.finishedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
    elapsedSeconds: f.elapsedSeconds ?? 0,
    correctedSeconds: f.correctedSeconds,
    letterScore: letterFrom(f.code),
    position: f.position ?? 0,
    adjustmentNote: f.adjustmentNote,
  );

  /// Finish records carry the event id in Postgres; the app model doesn't,
  /// so it is looked up from the start once and cached.
  final Map<String, String> _eventOfStart = {};

  Future<String> _eventId(String raceStartId) async {
    final cached = _eventOfStart[raceStartId];
    if (cached != null) return cached;
    final s = await starts.watchStart(raceStartId).first;
    if (s == null) throw StateError('Unknown race start $raceStartId');
    return _eventOfStart[raceStartId] = s.eventId;
  }

  Future<d.FinishRecord> _toFinish(FinishRecord f) async => d.FinishRecord(
    id: f.id,
    clubId: clubId,
    eventId: await _eventId(f.raceStartId),
    sailNumber: f.sailNumber,
    raceStartId: f.raceStartId,
    boatCheckinId: f.boatCheckinId,
    boatName: f.boatName,
    finishedAt: f.finishTimestamp,
    elapsedSeconds: f.elapsedSeconds,
    correctedSeconds: f.correctedSeconds,
    code: codeFrom(f.letterScore),
    position: f.position == 0 ? null : f.position,
    adjustmentNote: f.adjustmentNote,
  );

  // ── TimingRepository ─────────────────────────────────────────────────

  @override
  Stream<List<RaceStart>> watchRaceStarts(String eventId) =>
      starts.watchStarts(eventId).map((l) => l.map(_start).toList());

  @override
  Stream<RaceStart?> watchRaceStartById(String raceStartId) =>
      starts.watchStart(raceStartId).map((s) => s == null ? null : _start(s));

  @override
  Future<RaceStart> createRaceStart(RaceStart start) async {
    final id = await starts.saveStart(_toStart(start.copyWith(id: '')));
    return start.copyWith(id: id);
  }

  @override
  Future<void> updateRaceStart(RaceStart start) async {
    await starts.saveStart(_toStart(start));
  }

  @override
  Stream<List<FinishRecord>> watchFinishRecords(String raceStartId) => finishes
      .watchFinishesForStart(raceStartId)
      .map((l) => l.map(_finish).toList());

  @override
  Future<FinishRecord> recordFinish(FinishRecord record) async {
    // A record taken without signal already has its id, so sending it again
    // updates the same row instead of adding a second one.
    final id = await finishes.saveFinish(await _toFinish(record));
    return record.copyWith(id: id);
  }

  @override
  Future<void> updateFinishRecord(FinishRecord record) async {
    await finishes.saveFinish(await _toFinish(record));
  }

  @override
  Future<void> deleteFinishRecord(String id) => finishes.deleteFinish(id);

  @override
  Future<List<HandicapRating>> getHandicapRatings() async {
    final ratings = await boats.watchHandicapRatings(clubId).first;
    return [
      for (final r in ratings)
        HandicapRating(
          sailNumber: r.sailNumber,
          phrfRating: r.rating,
          boatClass: r.boatClass,
        ),
    ];
  }

  @override
  Future<void> publishResults(
    String raceStartId,
    List<FinishRecord> results,
  ) async {
    final rows = [for (final r in results) await _toFinish(r)];
    await finishes.saveAll(rows);
  }
}
