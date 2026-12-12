import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mpyc_raceday/core/clock.dart';
import 'package:raceday_domain/raceday_domain.dart';

import '../data/models/timing_models.dart';
import '../domain/signal_controller.dart';
import '../domain/timing_repository.dart';
import '../presentation/timing_providers.dart';
import 'horn_haptic_effects.dart';

/// Sound and haptic feedback for the start sequence.
abstract interface class StartSequenceEffects {
  /// A start signal was made (warning, preparatory, one-minute, start).
  void onSignal(StartSignal signal);

  /// A countdown mark was crossed ([secondsToStart] is 240, 180, ... 10..1).
  void onAlert(int secondsToStart);

  /// One horn for other signals (individual recall, etc.).
  void horn({int count = 1});
}

/// Horn and haptic feedback on the device. Override in tests.
final startSequenceEffectsProvider = Provider<StartSequenceEffects>((ref) {
  final effects = HornHapticEffects();
  ref.onDispose(() => unawaited(effects.dispose()));
  return effects;
});

/// Immutable snapshot the start sequence screen renders.
@immutable
class StartSequenceState {
  const StartSequenceState({
    required this.now,
    this.sequence,
    this.raceStart,
    this.xFlagUntil,
    this.config = StartSequenceConfig.rule26,
  });

  final DateTime now;

  /// Null when idle (before the warning signal, or after a reset).
  final StartSequence? sequence;
  final RaceStart? raceStart;
  final DateTime? xFlagUntil;
  final StartSequenceConfig config;

  bool get isIdle => sequence == null;
  bool get isStarted => sequence?.isStarted(now) ?? false;
  bool get isCountingDown => sequence != null && !isStarted;

  bool get warningFlag => sequence?.warningFlagUp(now) ?? false;
  bool get preparatoryFlag => sequence?.preparatoryFlagUp(now) ?? false;
  bool get individualRecallFlag =>
      xFlagUntil != null && now.isBefore(xFlagUntil!);

  /// Time to the start (negative after it); a full sequence when idle.
  Duration get timeToStart =>
      sequence?.timeToStart(now) ?? config.warningBeforeStart;

  StartSignal? get nextSignal => sequence?.nextSignal(now);

  /// Within the last ten seconds before the start.
  bool get isFinalCountdown =>
      isCountingDown && timeToStart <= const Duration(seconds: 10);

  StartSequenceState copyWith({
    DateTime? now,
    StartSequence? sequence,
    RaceStart? raceStart,
    DateTime? xFlagUntil,
    bool clearSequence = false,
    bool clearXFlag = false,
  }) => StartSequenceState(
    now: now ?? this.now,
    sequence: clearSequence ? null : (sequence ?? this.sequence),
    raceStart: raceStart ?? this.raceStart,
    xFlagUntil: clearXFlag ? null : (xFlagUntil ?? this.xFlagUntil),
    config: config,
  );
}

/// Runs the RC start sequence for one event.
///
/// Timing comes from [StartSequence], anchored to the warning signal's
/// wall-clock time, so the countdown stays right when ticks are late (phone
/// locked). Signals and the countdown never wait on the network: race start
/// records are written in the background, in order.
class StartSequenceController extends Notifier<StartSequenceState> {
  StartSequenceController(this.eventId);

  final String eventId;

  /// How often the clock is refreshed while a sequence runs.
  static const tickInterval = Duration(milliseconds: 200);

  Timer? _ticker;
  _RaceStartRecord? _record;
  DateTime? _lastTick;
  Future<void> _writes = Future.value();

  Clock get _clock => ref.read(clockProvider);
  SignalController get _signals => ref.read(signalControllerProvider);
  StartSequenceEffects get _effects => ref.read(startSequenceEffectsProvider);

  @override
  StartSequenceState build() {
    ref.onDispose(() => _ticker?.cancel());
    return StartSequenceState(now: _clock());
  }

  /// Makes the warning signal now and starts the countdown.
  Future<void> begin({int raceNumber = 1, String className = 'Fleet'}) async {
    if (!state.isIdle) return;
    final warningAt = await _signals.fireWarningSignal();
    final sequence = StartSequence(
      warningTime: warningAt,
      config: state.config,
    );
    _lastTick = warningAt;
    state = state.copyWith(
      now: _clock(),
      sequence: sequence,
      raceStart: RaceStart(
        id: '',
        eventId: eventId,
        raceNumber: raceNumber,
        className: className,
        warningSignalTime: warningAt,
      ),
      clearXFlag: true,
    );
    _effects.onSignal(StartSignal.warning);
    final record = _record = _RaceStartRecord(state.raceStart!);
    _enqueue((repo) async {
      final created = await repo.createRaceStart(record.value);
      // Keep any signal times recorded while the create was in flight.
      record.value = _mergeTimes(created, record.value);
      record.saved = true;
      await repo.updateRaceStart(record.value);
      _publish(record);
    });
    _startTicker();
  }

  /// Advances the clock and makes any signals that fell due since the last
  /// tick. Called by the internal ticker; public for tests.
  @visibleForTesting
  void tick() {
    final sequence = state.sequence;
    final now = _clock();
    if (sequence == null) {
      state = state.copyWith(now: now);
      return;
    }
    final after = _lastTick ?? now;
    _lastTick = now;
    final due = sequence.signalsDue(after: after, upTo: now);
    final alerts = sequence.alertsDue(after: after, upTo: now);
    state = state.copyWith(now: now);
    for (final signal in due) {
      unawaited(_makeSignal(signal));
    }
    for (final a in alerts) {
      _effects.onAlert(a);
    }
  }

  /// Jumps to the next signal and makes it now (RC "advance" button).
  void advanceToNextSignal() {
    final sequence = state.sequence;
    if (sequence == null) return;
    final now = _clock();
    final next = sequence.nextSignal(now);
    if (next == null) return;
    // Treat the jump as a fresh window so only [next] fires.
    _lastTick = now.subtract(const Duration(microseconds: 1));
    state = state.copyWith(sequence: sequence.advancedTo(next, now));
    tick();
  }

  /// General recall: one recall signal, sequence back to idle.
  Future<void> generalRecall() async {
    await _signals.fireRecallSignal();
    _persistFlag((s) => s.copyWith(isGeneralRecall: true));
    _reset();
  }

  /// Postponement (AP): sequence back to idle.
  Future<void> postpone() async {
    await _signals.firePostponeSignal();
    _effects.horn(count: 2);
    _persistFlag((s) => s.copyWith(isPostponed: true));
    _reset();
  }

  /// Abandonment (N): sequence back to idle. Recorded as postponed until the
  /// data model has an abandoned flag.
  void abandon() {
    _effects.horn(count: 3);
    _persistFlag((s) => s.copyWith(isPostponed: true));
    _reset();
  }

  /// Individual recall (X flag). The flag stays up until the RRS 29.1
  /// deadline: four minutes after the start.
  Future<void> individualRecall() async {
    final sequence = state.sequence;
    if (sequence == null) return;
    await _signals.fireIndividualRecallSignal();
    _effects.horn();
    state = state.copyWith(
      xFlagUntil: individualRecallFlagDeadline(sequence.startTime),
    );
  }

  /// Lowers the X flag early (all OCS boats have returned).
  void clearIndividualRecall() => state = state.copyWith(clearXFlag: true);

  Future<void> _makeSignal(StartSignal signal) async {
    _effects.onSignal(signal);
    if (!ref.mounted) return;
    switch (signal) {
      case StartSignal.warning:
        break; // made in begin()
      case StartSignal.preparatory:
        final at = await _signals.firePreparatorySignal();
        _persistFlag((s) => s.copyWith(prepSignalTime: at));
      case StartSignal.oneMinute:
        await _signals.removePreparatorySignal();
      case StartSignal.start:
        final at = await _signals.fireStartSignal();
        _persistFlag((s) => s.copyWith(startTime: at));
    }
  }

  void _persistFlag(RaceStart Function(RaceStart) change) {
    if (!ref.mounted) return;
    final record = _record;
    if (record == null) return;
    record.value = change(record.value);
    _publish(record);
    _enqueue((repo) async {
      if (record.saved) await repo.updateRaceStart(record.value);
    });
  }

  /// Shows [record] in the state if it belongs to the running sequence.
  void _publish(_RaceStartRecord record) {
    if (ref.mounted && identical(record, _record) && !state.isIdle) {
      state = state.copyWith(raceStart: record.value);
    }
  }

  /// Runs repository writes one after another, off the countdown's path.
  /// A failed write is reported but never stops the sequence.
  void _enqueue(Future<void> Function(TimingRepository repo) write) {
    final repo = ref.read(timingRepositoryProvider);
    _writes = _writes.then((_) => write(repo)).catchError((
      Object e,
      StackTrace st,
    ) {
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: e,
          stack: st,
          library: 'start sequence',
          context: ErrorDescription('saving the race start'),
        ),
      );
    });
  }

  /// Completes when all queued writes have finished (for tests).
  @visibleForTesting
  Future<void> get pendingWrites => _writes;

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(tickInterval, (_) => tick());
  }

  void _reset() {
    _record = null;
    _ticker?.cancel();
    _ticker = null;
    _lastTick = null;
    state = StartSequenceState(now: _clock(), config: state.config);
  }

  static RaceStart _mergeTimes(RaceStart created, RaceStart local) =>
      created.copyWith(
        warningSignalTime: local.warningSignalTime,
        prepSignalTime: local.prepSignalTime,
        startTime: local.startTime,
        isGeneralRecall: local.isGeneralRecall,
        isPostponed: local.isPostponed,
      );
}

final startSequenceControllerProvider = NotifierProvider.autoDispose
    .family<StartSequenceController, StartSequenceState, String>(
      StartSequenceController.new,
    );

/// The race start being written for one sequence. Writes queued for a
/// sequence keep updating its record even after a reset.
class _RaceStartRecord {
  _RaceStartRecord(this.value);
  RaceStart value;
  bool saved = false;
}
