/// Decides when a start horn has sounded from microphone level readings.
///
/// Levels come from `noise_meter`, which scales full-scale input to
/// 20·log10(2^15) ≈ 90.3 dB. They are not calibrated sound pressure levels,
/// so a threshold above 90 can never fire. A horn near the phone drives the
/// mic close to full scale; speech and wind stay well below it. Requiring the
/// level to hold for [minDuration] rejects claps, bangs and hull slaps.
class HornDetector {
  HornDetector({
    this.thresholdDb = defaultThresholdDb,
    this.minDuration = defaultMinDuration,
  });

  /// Highest level the meter can report.
  static const double fullScaleDb = 90.3;
  static const double defaultThresholdDb = 80.0;
  static const Duration defaultMinDuration = Duration(milliseconds: 300);

  final double thresholdDb;
  final Duration minDuration;

  DateTime? _loudSince;
  bool _detected = false;

  bool get detected => _detected;

  /// Fraction of full scale for a level meter, 0 to 1.
  static double meterFraction(double db) =>
      (sanitize(db) / fullScaleDb).clamp(0.0, 1.0);

  /// Silence reports -infinity and bad buffers NaN; show those as 0.
  static double sanitize(double db) => db.isFinite && db > 0 ? db : 0;

  /// Feeds one reading. Returns true once, on the reading that confirms a horn.
  bool add(double db, DateTime at) {
    if (_detected) return false;
    if (sanitize(db) < thresholdDb) {
      _loudSince = null;
      return false;
    }
    final since = _loudSince ??= at;
    if (at.difference(since) >= minDuration) {
      _detected = true;
      return true;
    }
    return false;
  }

  void reset() {
    _loudSince = null;
    _detected = false;
  }
}
