import 'package:apple_maps_flutter/apple_maps_flutter.dart' as amaps;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:latlong2/latlong.dart';
import 'package:mpyc_raceday/core/map_config.dart';

/// A platform-neutral map pin for [RaceMapView].
class RaceMapPin {
  const RaceMapPin({
    required this.id,
    required this.position,
    required this.label,
    this.subtitle,
    this.color = Colors.orange,
    this.webMarker,
    this.onTap,
  });

  final String id;
  final LatLng position;
  final String label;
  final String? subtitle;
  final Color color;

  /// Optional custom Flutter marker rendered on web/desktop [FlutterMap].
  final Marker? webMarker;
  final VoidCallback? onTap;
}

/// A platform-neutral polyline for [RaceMapView].
class RaceMapLine {
  const RaceMapLine({
    required this.id,
    required this.points,
    this.color = Colors.blue,
    this.width = 3.0,
  });

  final String id;
  final List<LatLng> points;
  final Color color;
  final double width;
}

/// Optional imperative camera controller for [RaceMapView].
class RaceMapController {
  gmaps.GoogleMapController? _google;
  amaps.AppleMapController? _apple;
  final MapController _flutterMap = MapController();

  void move(LatLng center, double zoom) {
    final g = _google;
    if (g != null) {
      g.animateCamera(
        gmaps.CameraUpdate.newLatLngZoom(
          gmaps.LatLng(center.latitude, center.longitude),
          zoom,
        ),
      );
      return;
    }
    final a = _apple;
    if (a != null) {
      a.animateCamera(
        amaps.CameraUpdate.newLatLngZoom(
          amaps.LatLng(center.latitude, center.longitude),
          zoom,
        ),
      );
      return;
    }
    try {
      _flutterMap.move(center, zoom);
    } catch (_) {
      // Not attached yet.
    }
  }
}

/// Cross-platform map widget:
/// - Android: native Google Maps (`google_maps_flutter`)
/// - iOS: native Apple Maps (`apple_maps_flutter` / MapKit)
/// - Web & Desktop: `flutter_map` with CARTO tiles
class RaceMapView extends StatefulWidget {
  const RaceMapView({
    super.key,
    required this.initialCenter,
    this.initialZoom = 13.5,
    this.pins = const [],
    this.lines = const [],
    this.controller,
    this.interactive = true,
    this.showUserLocation = false,
  });

  final LatLng initialCenter;
  final double initialZoom;
  final List<RaceMapPin> pins;
  final List<RaceMapLine> lines;
  final RaceMapController? controller;
  final bool interactive;
  final bool showUserLocation;

  @override
  State<RaceMapView> createState() => _RaceMapViewState();
}

class _RaceMapViewState extends State<RaceMapView> {
  late final RaceMapController _controller =
      widget.controller ?? RaceMapController();

  bool get _useGoogleMaps =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get _useAppleMaps =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Widget build(BuildContext context) {
    if (_useGoogleMaps) return _buildGoogleMap();
    if (_useAppleMaps) return _buildAppleMap();
    return _buildFlutterMap();
  }

  Widget _buildGoogleMap() {
    final markers = <gmaps.Marker>{
      for (final p in widget.pins)
        gmaps.Marker(
          markerId: gmaps.MarkerId(p.id),
          position: gmaps.LatLng(p.position.latitude, p.position.longitude),
          icon: gmaps.BitmapDescriptor.defaultMarkerWithHue(
            HSVColor.fromColor(p.color).hue,
          ),
          infoWindow: gmaps.InfoWindow(title: p.label, snippet: p.subtitle),
          onTap: p.onTap,
        ),
    };

    final polylines = <gmaps.Polyline>{
      for (final l in widget.lines)
        if (l.points.length >= 2)
          gmaps.Polyline(
            polylineId: gmaps.PolylineId(l.id),
            points: [
              for (final pt in l.points) gmaps.LatLng(pt.latitude, pt.longitude),
            ],
            color: l.color,
            width: l.width.round().clamp(1, 12),
          ),
    };

    return gmaps.GoogleMap(
      initialCameraPosition: gmaps.CameraPosition(
        target: gmaps.LatLng(
          widget.initialCenter.latitude,
          widget.initialCenter.longitude,
        ),
        zoom: widget.initialZoom,
      ),
      markers: markers,
      polylines: polylines,
      myLocationEnabled: widget.showUserLocation,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      compassEnabled: true,
      scrollGesturesEnabled: widget.interactive,
      zoomGesturesEnabled: widget.interactive,
      rotateGesturesEnabled: widget.interactive,
      tiltGesturesEnabled: false,
      gestureRecognizers: widget.interactive
          ? {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)}
          : const {},
      onMapCreated: (c) => _controller._google = c,
    );
  }

  Widget _buildAppleMap() {
    final annotations = <amaps.Annotation>{
      for (final p in widget.pins)
        amaps.Annotation(
          annotationId: amaps.AnnotationId(p.id),
          position: amaps.LatLng(p.position.latitude, p.position.longitude),
          infoWindow: amaps.InfoWindow(title: p.label, snippet: p.subtitle),
          onTap: p.onTap,
        ),
    };

    final polylines = <amaps.Polyline>{
      for (final l in widget.lines)
        if (l.points.length >= 2)
          amaps.Polyline(
            polylineId: amaps.PolylineId(l.id),
            points: [
              for (final pt in l.points) amaps.LatLng(pt.latitude, pt.longitude),
            ],
            color: l.color,
            width: l.width.round().clamp(1, 12),
          ),
    };

    return amaps.AppleMap(
      initialCameraPosition: amaps.CameraPosition(
        target: amaps.LatLng(
          widget.initialCenter.latitude,
          widget.initialCenter.longitude,
        ),
        zoom: widget.initialZoom,
      ),
      annotations: annotations,
      polylines: polylines,
      myLocationEnabled: widget.showUserLocation,
      myLocationButtonEnabled: false,
      compassEnabled: true,
      scrollGesturesEnabled: widget.interactive,
      zoomGesturesEnabled: widget.interactive,
      rotateGesturesEnabled: widget.interactive,
      pitchGesturesEnabled: false,
      gestureRecognizers: widget.interactive
          ? {Factory<OneSequenceGestureRecognizer>(EagerGestureRecognizer.new)}
          : const {},
      onMapCreated: (c) => _controller._apple = c,
    );
  }

  Widget _buildFlutterMap() {
    final markers = <Marker>[
      for (final p in widget.pins)
        p.webMarker ??
            Marker(
              point: p.position,
              width: 44,
              height: 44,
              child: GestureDetector(
                onTap: p.onTap,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.location_on, color: p.color, size: 24),
                    Text(
                      p.label,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    ];

    final polylines = <Polyline>[
      for (final l in widget.lines)
        if (l.points.length >= 2)
          Polyline(points: l.points, color: l.color, strokeWidth: l.width),
    ];

    return FlutterMap(
      mapController: _controller._flutterMap,
      options: MapOptions(
        initialCenter: widget.initialCenter,
        initialZoom: widget.initialZoom,
        interactionOptions: InteractionOptions(
          flags: widget.interactive ? InteractiveFlag.all : InteractiveFlag.none,
        ),
      ),
      children: [
        TileLayer(
          urlTemplate: MapConfig.cartoTileUrl,
          userAgentPackageName: MapConfig.userAgentPackageName,
        ),
        if (polylines.isNotEmpty) PolylineLayer(polylines: polylines),
        if (markers.isNotEmpty) MarkerLayer(markers: markers),
      ],
    );
  }
}
