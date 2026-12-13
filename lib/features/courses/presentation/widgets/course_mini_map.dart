import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:mpyc_raceday/core/theme.dart';

import '../../data/models/course_config.dart';
import '../../data/models/mark.dart';
import 'course_map_widget.dart';

/// Compact, 60fps GPS-proportional mini-map of a course for list cards.
/// Tap to expand into [showCourseMapSheet] with the interactive native map
/// and ordered list of marks.
class CourseMiniMap extends StatelessWidget {
  const CourseMiniMap({
    super.key,
    required this.course,
    required this.marks,
    this.size = 68,
    this.onTap,
  });

  final CourseConfig course;
  final List<Mark> marks;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final points = _resolveCoursePoints(course, marks);
    return Material(
      color: const Color(0xFFE6F2FA),
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Stack(
            children: [
              Positioned.fill(
                child: points.isEmpty
                    ? Center(
                        child: Icon(
                          Icons.map_outlined,
                          size: 24,
                          color: AppColors.primary.withAlpha(140),
                        ),
                      )
                    : CustomPaint(
                        painter: _CourseMiniMapPainter(points: points),
                      ),
              ),
              if (onTap != null)
                Positioned(
                  right: 3,
                  bottom: 3,
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: Colors.white.withAlpha(220),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: const Icon(
                      Icons.open_in_full,
                      size: 11,
                      color: AppColors.primary,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PlottedMark {
  const _PlottedMark({
    required this.lat,
    required this.lon,
    required this.label,
    required this.isStart,
  });

  final double lat;
  final double lon;
  final String label;
  final bool isStart;
}

Mark? _findMarkByIdOrCode(List<Mark> marks, String id) {
  for (final m in marks) {
    if (m.id == id || m.code == id || m.name == id) return m;
  }
  return null;
}

List<_PlottedMark> _resolveCoursePoints(CourseConfig course, List<Mark> marks) {
  final result = <_PlottedMark>[];

  final startMark = _findMarkByIdOrCode(marks, '1');
  if (startMark != null &&
      startMark.latitude != null &&
      startMark.longitude != null) {
    result.add(
      _PlottedMark(
        lat: startMark.latitude!,
        lon: startMark.longitude!,
        label: startMark.name,
        isStart: true,
      ),
    );
  }

  for (final cm in course.sequenceMarks) {
    final m = _findMarkByIdOrCode(marks, cm.markId);
    if (m == null || m.latitude == null || m.longitude == null) continue;
    result.add(
      _PlottedMark(
        lat: m.latitude!,
        lon: m.longitude!,
        label: m.name,
        isStart: cm.markId == '1',
      ),
    );
  }

  if (course.finishType == 'club_mark' && course.finishMarkId != null) {
    final fm = _findMarkByIdOrCode(marks, course.finishMarkId!);
    if (fm != null && fm.latitude != null && fm.longitude != null) {
      result.add(
        _PlottedMark(
          lat: fm.latitude!,
          lon: fm.longitude!,
          label: fm.name,
          isStart: false,
        ),
      );
    }
  } else if (startMark != null &&
      startMark.latitude != null &&
      startMark.longitude != null &&
      result.length >= 2) {
    result.add(
      _PlottedMark(
        lat: startMark.latitude!,
        lon: startMark.longitude!,
        label: startMark.name,
        isStart: true,
      ),
    );
  }

  return result;
}

class _CourseMiniMapPainter extends CustomPainter {
  const _CourseMiniMapPainter({required this.points});

  final List<_PlottedMark> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    double minLat = points.first.lat;
    double maxLat = points.first.lat;
    double minLon = points.first.lon;
    double maxLon = points.first.lon;
    for (final p in points) {
      minLat = math.min(minLat, p.lat);
      maxLat = math.max(maxLat, p.lat);
      minLon = math.min(minLon, p.lon);
      maxLon = math.max(maxLon, p.lon);
    }

    const pad = 12.0;
    final drawW = size.width - pad * 2;
    final drawH = size.height - pad * 2;
    final latSpan = math.max(maxLat - minLat, 0.004);
    final lonSpan = math.max(maxLon - minLon, 0.004);

    // Maintain aspect ratio (cos(lat) adjusts lon degrees at Monterey ~36.6°N).
    final midLatRad = ((minLat + maxLat) / 2) * math.pi / 180;
    final cosLat = math.cos(midLatRad);
    final scaledLonSpan = lonSpan * cosLat;
    final scale = math.min(drawW / scaledLonSpan, drawH / latSpan);

    final contentW = scaledLonSpan * scale;
    final contentH = latSpan * scale;
    final offsetX = pad + (drawW - contentW) / 2;
    final offsetY = pad + (drawH - contentH) / 2;

    Offset toOffset(_PlottedMark p) {
      final x = offsetX + (p.lon - minLon) * cosLat * scale;
      final y = offsetY + (maxLat - p.lat) * scale;
      return Offset(x, y);
    }

    final offsets = [for (final p in points) toOffset(p)];

    // Course legs polyline.
    if (offsets.length >= 2) {
      final linePaint = Paint()
        ..color = AppColors.primary.withAlpha(200)
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      final path = Path()..moveTo(offsets.first.dx, offsets.first.dy);
      for (var i = 1; i < offsets.length; i++) {
        path.lineTo(offsets[i].dx, offsets[i].dy);
      }
      canvas.drawPath(path, linePaint);
    }

    // Mark dots.
    final dotStroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final o = offsets[i];
      final fill = Paint()
        ..color = p.isStart ? const Color(0xFF16A34A) : AppColors.accent
        ..style = PaintingStyle.fill;
      canvas.drawCircle(o, p.isStart ? 4.2 : 3.4, fill);
      canvas.drawCircle(o, p.isStart ? 4.2 : 3.4, dotStroke);
    }
  }

  @override
  bool shouldRepaint(covariant _CourseMiniMapPainter oldDelegate) =>
      oldDelegate.points != points;
}

/// Opens an expandable full-height modal sheet with an interactive native map
/// (Google Maps on Android, Apple Maps on iOS, CARTO on web) and the ordered
/// list of marks for [course].
Future<void> showCourseMapSheet(
  BuildContext context, {
  required CourseConfig course,
  required List<Mark> marks,
  bool isSelected = false,
  VoidCallback? onSelect,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (sheetCtx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.88,
      minChildSize: 0.55,
      maxChildSize: 0.96,
      builder: (_, scrollController) {
        final sequence = course.sequenceMarks;
        final finishLabel =
            course.finishType == 'club_mark' && course.finishMarkId != null
            ? 'Finish at Mark ${course.finishMarkId}'
            : 'Finish at Committee Boat';

        return Column(
          children: [
            // Drag handle
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 4),
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: AppColors.primary,
                    child: Text(
                      course.courseNumber,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          course.courseName,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        Text(
                          '${course.windDirectionBand} · '
                          '${course.distanceNm.toStringAsFixed(1)} nm · '
                          '${sequence.length} rounding marks',
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(sheetCtx),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            // Map + Marks list
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.all(16),
                children: [
                  CourseMapWidget(
                    marks: marks,
                    course: course,
                    height: 300,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Course Marks (${sequence.length})',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Start row
                  const _MarkSequenceRow(
                    badge: 'S',
                    badgeColor: Color(0xFF16A34A),
                    title: 'Start — Committee Boat / Mark 1',
                    subtitle: 'Starting line',
                  ),
                  for (var i = 0; i < sequence.length; i++) ...[
                    _MarkSequenceRow(
                      badge: '${i + 1}',
                      badgeColor: AppColors.primary,
                      title: 'Mark ${sequence[i].markName}',
                      subtitle: _markSubtitle(marks, sequence[i]),
                      rounding: sequence[i].rounding,
                    ),
                  ],
                  // Finish row
                  _MarkSequenceRow(
                    badge: 'F',
                    badgeColor: Colors.red.shade700,
                    title: finishLabel,
                    subtitle: 'Finish line',
                  ),
                  if (course.notes.trim().isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Card(
                      color: Colors.amber.shade50,
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 18,
                              color: Colors.amber.shade900,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                course.notes,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                ],
              ),
            ),
            if (onSelect != null)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.pop(sheetCtx);
                        onSelect();
                      },
                      icon: Icon(
                        isSelected ? Icons.check_circle : Icons.flag,
                      ),
                      label: Text(
                        isSelected
                            ? 'Course ${course.courseNumber} Selected'
                            : 'Select Course ${course.courseNumber}',
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

String? _markSubtitle(List<Mark> marks, CourseMark cm) {
  final m = _findMarkByIdOrCode(marks, cm.markId);
  if (m?.description != null && m!.description!.trim().isNotEmpty) {
    return m.description!.trim();
  }
  if (m?.latitude != null && m?.longitude != null) {
    return '${m!.latitude!.toStringAsFixed(4)}, ${m.longitude!.toStringAsFixed(4)}';
  }
  return null;
}

class _MarkSequenceRow extends StatelessWidget {
  const _MarkSequenceRow({
    required this.badge,
    required this.badgeColor,
    required this.title,
    this.subtitle,
    this.rounding,
  });

  final String badge;
  final Color badgeColor;
  final String title;
  final String? subtitle;
  final MarkRounding? rounding;

  @override
  Widget build(BuildContext context) {
    final isPort = rounding == MarkRounding.port;
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        dense: true,
        leading: CircleAvatar(
          radius: 15,
          backgroundColor: badgeColor,
          child: Text(
            badge,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 12,
            ),
          ),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
        ),
        subtitle: subtitle != null
            ? Text(
                subtitle!,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              )
            : null,
        trailing: rounding != null
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (isPort ? Colors.red : Colors.green).withAlpha(24),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: (isPort ? Colors.red : Colors.green).withAlpha(120),
                  ),
                ),
                child: Text(
                  isPort ? 'PORT' : 'STBD',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: isPort ? Colors.red.shade700 : Colors.green.shade800,
                  ),
                ),
              )
            : null,
      ),
    );
  }
}
