import 'package:meta/meta.dart';

/// The visual and sound signals of a start sequence (RRS 26).
enum StartSignal { warning, preparatory, oneMinute, start }

/// Timing of a start sequence, measured back from the starting signal.
///
/// Offsets must decrease: warning > preparatory > one-minute > zero.
@immutable
class StartSequenceConfig {
  const StartSequenceConfig({
    this.warningBeforeStart = const Duration(minutes: 5),
    this.preparatoryBeforeStart = const Duration(minutes: 4),
    this.oneMinuteBeforeStart = const Duration(minutes: 1),
  });

  /// The standard RRS 26 sequence: warning 5:00, prep 4:00, one-minute 1:00.
  static const rule26 = StartSequenceConfig();

  /// A common dinghy sequence: warning 3:00, prep 2:00, one-minute 1:00.
  static const threeMinute = StartSequenceConfig(
    warningBeforeStart: Duration(minutes: 3),
    preparatoryBeforeStart: Duration(minutes: 2),
  );

  final Duration warningBeforeStart;
  final Duration preparatoryBeforeStart;
  final Duration oneMinuteBeforeStart;

  /// How long before the starting signal [signal] is made.
  Duration offset(StartSignal signal) => switch (signal) {
    StartSignal.warning => warningBeforeStart,
    StartSignal.preparatory => preparatoryBeforeStart,
    StartSignal.oneMinute => oneMinuteBeforeStart,
    StartSignal.start => Duration.zero,
  };
}

/// Where a sequence is at a given moment.
enum StartPhase {
  /// Before the warning signal.
  pending,

  /// Warning flag up, before the preparatory signal.
  warning,

  /// Preparatory flag up.
  preparatory,

  /// Preparatory flag down, last minute before the start.
  oneMinute,

  /// The starting signal has been made.
  started,
}

/// A start sequence anchored to wall-clock time.
///
/// Everything is computed from [warningTime] and the moment you ask about,
/// never by counting timer ticks, so the clock stays correct when ticks are
/// late or skipped (for example while the phone is locked).
@immutable
class StartSequence {
  const StartSequence({
    required this.warningTime,
    this.config = StartSequenceConfig.rule26,
  });

  /// A sequence whose warning signal is made at [now].
  factory StartSequence.beginAt(
    DateTime now, {
    StartSequenceConfig config = StartSequenceConfig.rule26,
  }) => StartSequence(warningTime: now, config: config);

  final DateTime warningTime;
  final StartSequenceConfig config;

  DateTime get startTime => warningTime.add(config.warningBeforeStart);

  /// When [signal] is (or was) due.
  DateTime signalTime(StartSignal signal) =>
      startTime.subtract(config.offset(signal));

  /// Time left to the start; negative once the race has started.
  Duration timeToStart(DateTime now) => startTime.difference(now);

  StartPhase phaseAt(DateTime now) {
    if (now.isBefore(warningTime)) return StartPhase.pending;
    if (now.isBefore(signalTime(StartSignal.preparatory))) {
      return StartPhase.warning;
    }
    if (now.isBefore(signalTime(StartSignal.oneMinute))) {
      return StartPhase.preparatory;
    }
    if (now.isBefore(startTime)) return StartPhase.oneMinute;
    return StartPhase.started;
  }

  bool isStarted(DateTime now) => !now.isBefore(startTime);

  /// Class (warning) flag is displayed from the warning signal to the start.
  bool warningFlagUp(DateTime now) =>
      !now.isBefore(warningTime) && now.isBefore(startTime);

  /// Preparatory flag is displayed from the preparatory to the one-minute signal.
  bool preparatoryFlagUp(DateTime now) =>
      phaseAt(now) == StartPhase.preparatory;

  /// The next signal still to come at [now], or null once started.
  StartSignal? nextSignal(DateTime now) {
    for (final s in StartSignal.values) {
      if (signalTime(s).isAfter(now)) return s;
    }
    return null;
  }

  /// Signals whose time falls in the window (`after`, `upTo`], in order.
  ///
  /// Call this on every tick with the previous tick's time as [after]: a late
  /// or skipped tick still yields every signal exactly once.
  List<StartSignal> signalsDue({
    required DateTime after,
    required DateTime upTo,
  }) => [
    for (final s in StartSignal.values)
      if (signalTime(s).isAfter(after) && !signalTime(s).isAfter(upTo)) s,
  ];

  /// Countdown alert marks (whole seconds before the start) crossed in the
  /// window (`after`, `upTo`]: each full minute and the last ten seconds.
  List<int> alertsDue({required DateTime after, required DateTime upTo}) {
    final marks = <int>[
      for (var m = config.warningBeforeStart.inMinutes - 1; m >= 1; m--) m * 60,
      for (var s = 10; s >= 1; s--) s,
    ];
    return [
      for (final m in marks)
        if (_crossed(startTime.subtract(Duration(seconds: m)), after, upTo)) m,
    ];
  }

  /// A new sequence jumped forward so that [signal] is made at [now]
  /// (the RC "skip to next signal" action).
  StartSequence advancedTo(StartSignal signal, DateTime now) => StartSequence(
    warningTime: now.subtract(
      config.warningBeforeStart - config.offset(signal),
    ),
    config: config,
  );

  static bool _crossed(DateTime t, DateTime after, DateTime upTo) =>
      t.isAfter(after) && !t.isAfter(upTo);

  @override
  bool operator ==(Object other) =>
      other is StartSequence &&
      other.warningTime == warningTime &&
      other.config == config;

  @override
  int get hashCode => Object.hash(warningTime, config);
}

/// When the individual recall flag (X) must come down (RRS 29.1): when all
/// OCS boats have returned, but no later than four minutes after the start
/// or one minute before a later starting signal, whichever is earlier.
DateTime individualRecallFlagDeadline(
  DateTime startTime, {
  DateTime? nextStartTime,
}) {
  final fourMinutes = startTime.add(const Duration(minutes: 4));
  if (nextStartTime == null) return fourMinutes;
  final oneBeforeNext = nextStartTime.subtract(const Duration(minutes: 1));
  return oneBeforeNext.isBefore(fourMinutes) ? oneBeforeNext : fourMinutes;
}

/// Formats a race clock: `04:59` before the start, `+01:05` after it, and
/// `+1:02:03` past an hour.
String formatRaceClock(Duration timeToStart) {
  final elapsed = timeToStart.isNegative;
  // Count down in whole seconds, rounding up so 4:59.2 shows 05:00 → 04:59.
  final totalMs = timeToStart.inMilliseconds.abs();
  final secs = elapsed ? totalMs ~/ 1000 : (totalMs + 999) ~/ 1000;
  final h = secs ~/ 3600;
  final m = (secs % 3600) ~/ 60;
  final s = secs % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  final body = h > 0 ? '$h:${two(m)}:${two(s)}' : '${two(m)}:${two(s)}';
  return elapsed ? '+$body' : body;
}
