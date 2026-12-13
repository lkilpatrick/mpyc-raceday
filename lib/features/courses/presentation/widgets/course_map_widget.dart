import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:mpyc_raceday/core/club_branding_provider.dart';
import 'package:mpyc_raceday/core/theme.dart';
import 'package:mpyc_raceday/shared/widgets/race_map_view.dart';

import '../../data/models/course_config.dart';
import '../../data/models/mark.dart';

/// Interactive map of the race marks and course legs.
class CourseMapWidget extends ConsumerStatefulWidget {
  const CourseMapWidget({
    super.key,
    required this.marks,
    this.course,
    this.selectedMarkId,
    this.onMarkTap,
    this.height = 500,
  });

  final List<Mark> marks;
  final CourseConfig? course;
  final String? selectedMarkId;
  final ValueChanged<Mark>? onMarkTap;
  final double height;

  @override
  ConsumerState<CourseMapWidget> createState() => _CourseMapWidgetState();
}

class _CourseMapWidgetState extends ConsumerState<CourseMapWidget> {
  final RaceMapController _mapController = RaceMapController();

  @override
  Widget build(BuildContext context) {
    final mapCfg = ref.watch(clubMapConfigProvider);
    final center =
        ClubMapConfig.centroid(
          widget.marks.map((m) => (lat: m.latitude, lon: m.longitude)),
        ) ??
        mapCfg.center;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        height: widget.height,
        child: RaceMapView(
          controller: _mapController,
          initialCenter: center,
          initialZoom: mapCfg.zoom,
          lines: widget.course != null ? _buildCourseLines() : const [],
          pins: _buildMarkPins(),
        ),
      ),
    );
  }

  List<RaceMapLine> _buildCourseLines() {
    final points = courseRoutePoints(widget.course!, widget.marks);
    if (points.length < 2) return const [];

    return [
      RaceMapLine(
        id: 'course_legs',
        points: points,
        color: AppColors.secondary.withAlpha(200),
        width: 3,
      ),
    ];
  }

  List<RaceMapPin> _buildMarkPins() {
    final pins = <RaceMapPin>[];

    for (final m in widget.marks) {
      if (m.latitude == null || m.longitude == null) continue;

      final isSelected = widget.selectedMarkId == m.id;
      final isInflatable = m.type == 'inflatable' || m.type == 'temporary';
      final isCourseActive =
          widget.course != null &&
          widget.course!.marks.any((cm) => cm.markId == m.id);
      // Mark 1 is always on the course (implicit start/finish)
      final isStart = m.id == '1';

      final color = isSelected
          ? AppColors.accent
          : isStart
          ? Colors.green
          : isCourseActive
          ? AppColors.primary
          : isInflatable
          ? Colors.orange
          : AppColors.primary.withAlpha(180);

      final pos = LatLng(m.latitude!, m.longitude!);
      pins.add(
        RaceMapPin(
          id: 'course_mark_${m.id}',
          position: pos,
          label: 'Mark ${m.name}',
          shortLabel: m.name,
          subtitle: isStart ? 'START/FINISH' : null,
          color: color,
          kind: RaceMapPinKind.mark,
          isSelected: isSelected,
          onTap: widget.onMarkTap != null ? () => widget.onMarkTap!(m) : null,
          webMarker: Marker(
            point: pos,
            width: 60,
            height: 50,
            child: GestureDetector(
              onTap: widget.onMarkTap != null
                  ? () => widget.onMarkTap!(m)
                  : null,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: isSelected ? 32 : 28,
                    height: isSelected ? 32 : 28,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: Colors.white,
                        width: isSelected ? 3 : 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha(100),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Center(
                      child: Text(
                        m.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                  if (isStart)
                    Container(
                      margin: const EdgeInsets.only(top: 1),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.green.withAlpha(220),
                        borderRadius: BorderRadius.circular(3),
                      ),
                      child: const Text(
                        'START/FINISH',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 6,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return pins;
  }
}

/// Chart coordinates for the start, ordered rounding marks and finish.
List<LatLng> courseRoutePoints(CourseConfig course, List<Mark> marks) {
  final byId = <String, LatLng>{};
  for (final mark in marks) {
    final lat = mark.latitude;
    final lon = mark.longitude;
    if (lat == null || lon == null) continue;
    final point = LatLng(lat, lon);
    byId[mark.id] = point;
    if (mark.code != null) byId[mark.code!] = point;
  }
  final start = byId['1'];
  final finish = course.finishType == 'club_mark'
      ? byId[course.finishMarkId]
      : start;
  return [
    ?start,
    for (final mark in course.sequenceMarks) ?byId[mark.markId],
    ?finish,
  ];
}
