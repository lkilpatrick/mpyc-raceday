import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Visual kind for a pin rendered by `RaceMapView`.
enum RaceMapPinKind {
  /// Directional sailboat hull rotated by heading, with compact sail badge.
  boat,

  /// Race committee signal boat with distinct hull styling.
  rcBoat,

  /// Circular course mark buoy with short code inside.
  mark,
}

/// Immutable visual specification for a rasterized native map marker icon.
class RaceMapMarkerSpec {
  RaceMapMarkerSpec({
    required this.kind,
    required this.shortLabel,
    required this.color,
    this.headingDeg,
    this.isStale = false,
    this.isSelected = false,
    required double devicePixelRatio,
  }) : headingBucket = quantizeHeading(headingDeg),
       pixelRatio = quantizePixelRatio(devicePixelRatio);

  final RaceMapPinKind kind;
  final String shortLabel;
  final Color color;
  final double? headingDeg;
  final int headingBucket;
  final bool isStale;
  final bool isSelected;
  final double pixelRatio;

  /// Quantizes heading to 15-degree buckets (0..23) so straight legs reuse
  /// cached icons and keep Apple Maps annotation IDs stable for smooth motion.
  static int quantizeHeading(double? headingDeg) {
    if (headingDeg == null || headingDeg.isNaN || headingDeg.isInfinite) {
      return 0;
    }
    final normalized = ((headingDeg % 360) + 360) % 360;
    return (normalized / 15.0).round() % 24;
  }

  /// Quantizes device pixel ratio to 0.5 steps in [1.0, 3.0].
  static double quantizePixelRatio(double dpr) {
    final clamped = dpr.clamp(1.0, 3.0);
    return (clamped * 2).round() / 2.0;
  }

  /// Heading angle in radians for the quantized bucket (0 = North/up).
  double get headingRadians => headingBucket * 15.0 * math.pi / 180.0;

  /// Logical size (in logical points) of the rendered icon.
  Size get logicalSize => switch (kind) {
    RaceMapPinKind.mark =>
      isSelected ? const Size(42, 42) : const Size(36, 36),
    RaceMapPinKind.boat || RaceMapPinKind.rcBoat => const Size(76, 52),
  };

  /// Anchor point in normalized icon coordinates [0..1]x[0..1] placed at the
  /// exact GPS coordinate (center of mark circle or center of boat hull).
  Offset get anchor => switch (kind) {
    RaceMapPinKind.mark => const Offset(0.5, 0.5),
    RaceMapPinKind.boat || RaceMapPinKind.rcBoat => const Offset(0.5, 19 / 52),
  };

  /// Deterministic key identifying the exact visual appearance of this marker.
  String get cacheKey =>
      '${kind.name}|$shortLabel|${color.toARGB32().toRadixString(16)}|'
      'h$headingBucket|s${isStale ? 1 : 0}|sel${isSelected ? 1 : 0}|'
      'dpr${(pixelRatio * 10).round()}';

  @override
  bool operator ==(Object other) =>
      other is RaceMapMarkerSpec && other.cacheKey == cacheKey;

  @override
  int get hashCode => cacheKey.hashCode;
}

/// Renders and caches crisp Retina PNG bitmaps for boats and course marks so
/// native Apple Maps (iOS) and Google Maps (Android) draw real boats and buoys
/// instead of generic map pins.
class RaceMapMarkerRenderer {
  RaceMapMarkerRenderer._();

  static const int _maxCacheEntries = 256;
  static final LinkedHashMap<String, Uint8List> _cache =
      LinkedHashMap<String, Uint8List>();
  static final Map<String, Future<Uint8List>> _inFlight = {};

  /// Returns cached PNG bytes immediately if already rendered, else `null`.
  static Uint8List? getCached(RaceMapMarkerSpec spec) {
    final hit = _cache.remove(spec.cacheKey);
    if (hit != null) {
      _cache[spec.cacheKey] = hit;
    }
    return hit;
  }

  /// Renders (or retrieves from cache) PNG bytes for [spec].
  static Future<Uint8List> render(RaceMapMarkerSpec spec) {
    final cached = getCached(spec);
    if (cached != null) return Future<Uint8List>.value(cached);
    final pending = _inFlight[spec.cacheKey];
    if (pending != null) return pending;

    final future = _rasterize(spec).then((bytes) {
      _inFlight.remove(spec.cacheKey);
      _cache[spec.cacheKey] = bytes;
      while (_cache.length > _maxCacheEntries) {
        _cache.remove(_cache.keys.first);
      }
      return bytes;
    }, onError: (Object err, StackTrace st) {
      _inFlight.remove(spec.cacheKey);
      Error.throwWithStackTrace(err, st);
    });
    _inFlight[spec.cacheKey] = future;
    return future;
  }

  @visibleForTesting
  static void clearCache() {
    _cache.clear();
    _inFlight.clear();
  }

  static Future<Uint8List> _rasterize(RaceMapMarkerSpec spec) async {
    final size = spec.logicalSize;
    final dpr = spec.pixelRatio;
    final widthPx = (size.width * dpr).round();
    final heightPx = (size.height * dpr).round();

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, widthPx.toDouble(), heightPx.toDouble()),
    );
    canvas.scale(dpr, dpr);

    switch (spec.kind) {
      case RaceMapPinKind.mark:
        _paintMark(canvas, size, spec);
      case RaceMapPinKind.boat:
      case RaceMapPinKind.rcBoat:
        _paintBoat(canvas, size, spec);
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(widthPx, heightPx);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    if (byteData == null) {
      throw StateError('Failed to encode map marker PNG for ${spec.cacheKey}');
    }
    return byteData.buffer.asUint8List();
  }

  static void _paintMark(Canvas canvas, Size size, RaceMapMarkerSpec spec) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = (size.width / 2) - 3.0;

    // Soft drop shadow
    canvas.drawCircle(
      center.translate(0, 1.5),
      outerRadius,
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2),
    );

    // Dark navy outer casing for contrast over light ocean tiles
    canvas.drawCircle(
      center,
      outerRadius,
      Paint()..color = const Color(0xFF082236),
    );

    // White ring
    canvas.drawCircle(
      center,
      outerRadius - 1.4,
      Paint()..color = Colors.white,
    );

    // Colored buoy interior
    canvas.drawCircle(
      center,
      outerRadius - (spec.isSelected ? 4.0 : 3.2),
      Paint()..color = spec.color,
    );

    // Short mark code centered inside the buoy
    final text = _compactMarkCode(spec.shortLabel);
    if (text.isNotEmpty) {
      final fontSize = text.length <= 2
          ? 12.5
          : text.length == 3
          ? 10.0
          : 8.5;
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: Colors.white,
            fontSize: fontSize,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.2,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: outerRadius * 1.7);

      painter.paint(
        canvas,
        Offset(
          center.dx - painter.width / 2,
          center.dy - painter.height / 2,
        ),
      );
    }
  }

  static void _paintBoat(Canvas canvas, Size size, RaceMapMarkerSpec spec) {
    final hullCenter = Offset(size.width / 2, 19);
    final isRc = spec.kind == RaceMapPinKind.rcBoat;
    final fillColor = spec.isStale
        ? const Color(0xFF94A3B8)
        : (isRc ? const Color(0xFFDC2626) : spec.color);

    // 1. Directional sailboat hull rotated to heading (matches watch/screen.mjs)
    canvas.save();
    canvas.translate(hullCenter.dx, hullCenter.dy);
    canvas.rotate(spec.headingRadians);

    final hullPath = Path()
      ..moveTo(0, -14)
      ..quadraticBezierTo(9.5, -3, 7, 11)
      ..lineTo(-7, 11)
      ..quadraticBezierTo(-9.5, -3, 0, -14)
      ..close();

    // Soft drop shadow
    canvas.drawPath(
      hullPath.shift(const Offset(0, 1.5)),
      Paint()
        ..color = const Color(0x55000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.0),
    );

    // White halo so dark hulls pop on ocean/satellite tiles
    canvas.drawPath(
      hullPath,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.8
        ..strokeJoin = StrokeJoin.round,
    );

    // Colored hull fill
    canvas.drawPath(hullPath, Paint()..color = fillColor);

    // Dark navy outline casing
    canvas.drawPath(
      hullPath,
      Paint()
        ..color = const Color(0xFF041A2B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeJoin = StrokeJoin.round,
    );

    if (isRc) {
      // Distinct white cabin + gold stripe for RC signal boat
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-4, -3, 8, 9),
          const Radius.circular(2),
        ),
        Paint()..color = Colors.white.withValues(alpha: 0.9),
      );
      canvas.drawCircle(
        const Offset(0, -6.5),
        2.0,
        Paint()..color = const Color(0xFFFBBF24),
      );
    } else {
      // Subtle mainsail boom / centerline + mast dot
      canvas.drawLine(
        const Offset(0, -7.5),
        const Offset(0, 6.5),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.85)
          ..strokeWidth = 1.6
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(
        const Offset(0, -2.5),
        2.0,
        Paint()..color = Colors.white,
      );
    }

    canvas.restore();

    // 2. Compact high-contrast sail/boat pill right below the hull
    final badgeText = _compactBoatLabel(spec.shortLabel);
    if (badgeText.isNotEmpty) {
      final painter = TextPainter(
        text: TextSpan(
          text: badgeText,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 10.0,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.1,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: size.width - 14);

      final pillWidth = (painter.width + 10).clamp(24.0, size.width - 4);
      const pillHeight = 16.0;
      final pillRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          (size.width - pillWidth) / 2,
          size.height - pillHeight - 2,
          pillWidth,
          pillHeight,
        ),
        const Radius.circular(5),
      );

      canvas.drawRRect(
        pillRect,
        Paint()
          ..color = spec.isStale
              ? const Color(0xD9475569)
              : const Color(0xE6071C2B),
      );
      canvas.drawRRect(
        pillRect,
        Paint()
          ..color = Colors.white.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0,
      );

      painter.paint(
        canvas,
        Offset(
          (size.width - painter.width) / 2,
          pillRect.top + (pillHeight - painter.height) / 2,
        ),
      );
    }
  }

  static String _compactMarkCode(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final stripped = trimmed.replaceFirst(
      RegExp(r'^Mark\s+', caseSensitive: false),
      '',
    );
    return stripped.length <= 4 ? stripped : stripped.substring(0, 4);
  }

  static String _compactBoatLabel(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    return trimmed.length <= 9 ? trimmed : trimmed.substring(0, 9);
  }
}

/// Computes a bearing in degrees clockwise from North between two coordinates,
/// useful when a replay track point does not store an explicit heading.
double bearingDegrees(double lat1, double lon1, double lat2, double lon2) {
  final phi1 = lat1 * math.pi / 180;
  final phi2 = lat2 * math.pi / 180;
  final dLon = (lon2 - lon1) * math.pi / 180;
  final y = math.sin(dLon) * math.cos(phi2);
  final x =
      math.cos(phi1) * math.sin(phi2) -
      math.sin(phi1) * math.cos(phi2) * math.cos(dLon);
  return ((math.atan2(y, x) * 180 / math.pi) + 360) % 360;
}
