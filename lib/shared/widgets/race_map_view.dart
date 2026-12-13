import 'dart:async';

import 'package:apple_maps_flutter/apple_maps_flutter.dart' as amaps;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gmaps;
import 'package:latlong2/latlong.dart';
import 'package:mpyc_raceday/core/map_config.dart';
import 'package:mpyc_raceday/shared/widgets/race_map_markers.dart';

export 'package:mpyc_raceday/shared/widgets/race_map_markers.dart'
    show RaceMapPinKind, bearingDegrees;

/// A platform-neutral map pin for [RaceMapView].
class RaceMapPin {
  const RaceMapPin({
    required this.id,
    required this.position,
    required this.label,
    this.subtitle,
    this.color = Colors.orange,
    this.kind = RaceMapPinKind.mark,
    this.shortLabel,
    this.heading,
    this.isStale = false,
    this.isSelected = false,
    this.webMarker,
    this.onTap,
  });

  final String id;
  final LatLng position;
  final String label;
  final String? subtitle;
  final Color color;

  /// Visual symbol drawn on native iOS/Android maps (and fallback web markers).
  final RaceMapPinKind kind;

  /// Compact badge code rendered inside a mark buoy (e.g. `1`, `X`) or below a
  /// drawn boat hull (e.g. `101`, `DEMO-1`). Defaults to [label].
  final String? shortLabel;

  /// Boat heading in degrees clockwise from North (0..360) for rotated hulls.
  final double? heading;

  /// Whether a boat's GPS signal is stale (>60s old).
  final bool isStale;

  /// Whether a course mark is currently highlighted/selected.
  final bool isSelected;

  /// Optional custom Flutter marker rendered on web/desktop [FlutterMap].
  final Marker? webMarker;
  final VoidCallback? onTap;

  /// Builds the visual spec used to rasterize and cache this pin's bitmap.
  RaceMapMarkerSpec markerSpec(double devicePixelRatio) => RaceMapMarkerSpec(
    kind: kind,
    shortLabel: shortLabel ?? label,
    color: color,
    headingDeg: heading,
    isStale: isStale,
    isSelected: isSelected,
    devicePixelRatio: devicePixelRatio,
  );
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

  final Map<String, amaps.BitmapDescriptor> _appleIcons = {};
  final Map<String, gmaps.BitmapDescriptor> _googleIcons = {};
  double _lastDpr = 2.0;

  bool get _useGoogleMaps =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  bool get _useAppleMaps =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _lastDpr = MediaQuery.devicePixelRatioOf(context);
    _prepareNativeIcons();
  }

  @override
  void didUpdateWidget(covariant RaceMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _prepareNativeIcons();
  }

  void _prepareNativeIcons() {
    if (!_useAppleMaps && !_useGoogleMaps) return;

    final missing = <RaceMapMarkerSpec>[];
    for (final p in widget.pins) {
      final spec = p.markerSpec(_lastDpr);
      final key = spec.cacheKey;
      final alreadyHave = _useAppleMaps
          ? _appleIcons.containsKey(key)
          : _googleIcons.containsKey(key);
      if (alreadyHave) continue;

      final cachedBytes = RaceMapMarkerRenderer.getCached(spec);
      if (cachedBytes != null) {
        _storeDescriptor(spec, cachedBytes);
      } else {
        missing.add(spec);
      }
    }

    if (missing.isEmpty) return;

    // Deduplicate specs within this batch before rasterizing.
    final unique = <String, RaceMapMarkerSpec>{
      for (final s in missing) s.cacheKey: s,
    };
    unawaited(
      Future.wait(
        unique.values.map((spec) async {
          final bytes = await RaceMapMarkerRenderer.render(spec);
          return (spec, bytes);
        }),
      ).then((results) {
        if (!mounted) return;
        setState(() {
          for (final (spec, bytes) in results) {
            _storeDescriptor(spec, bytes);
          }
        });
      }),
    );
  }

  void _storeDescriptor(RaceMapMarkerSpec spec, Uint8List bytes) {
    if (_useAppleMaps) {
      _appleIcons[spec.cacheKey] = amaps.BitmapDescriptor.fromBytes(bytes);
    } else if (_useGoogleMaps) {
      _googleIcons[spec.cacheKey] = gmaps.BitmapDescriptor.bytes(
        bytes,
        imagePixelRatio: spec.pixelRatio,
      );
    }
  }

  double _zIndexFor(RaceMapPinKind kind) => switch (kind) {
    RaceMapPinKind.mark => 1.0,
    RaceMapPinKind.boat => 2.0,
    RaceMapPinKind.rcBoat => 3.0,
  };

  @override
  Widget build(BuildContext context) {
    if (_useGoogleMaps) return _buildGoogleMap();
    if (_useAppleMaps) return _buildAppleMap();
    return _buildFlutterMap();
  }

  Widget _buildGoogleMap() {
    final markers = <gmaps.Marker>{};
    for (final p in widget.pins) {
      final spec = p.markerSpec(_lastDpr);
      final customIcon = _googleIcons[spec.cacheKey];
      if (customIcon == null) continue;
      markers.add(
        gmaps.Marker(
          markerId: gmaps.MarkerId(p.id),
          position: gmaps.LatLng(p.position.latitude, p.position.longitude),
          icon: customIcon,
          anchor: spec.anchor,
          zIndexInt: _zIndexFor(p.kind).round(),
          infoWindow: gmaps.InfoWindow(title: p.label, snippet: p.subtitle),
          onTap: p.onTap,
        ),
      );
    }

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
    final annotations = <amaps.Annotation>{};
    for (final p in widget.pins) {
      final spec = p.markerSpec(_lastDpr);
      final customIcon = _appleIcons[spec.cacheKey];
      // Wait for custom bitmap bytes rather than flashing a default red pin
      // (apple_maps_flutter reuses MKPinAnnotationView if an ID starts as PIN).
      if (customIcon == null) continue;

      // Include the visual spec key in the annotation ID so turning >=15 deg,
      // going stale, or selecting a mark cleanly refreshes the UIImage, while
      // steady-heading GPS movement keeps the same ID for smooth animation.
      annotations.add(
        amaps.Annotation(
          annotationId: amaps.AnnotationId('${p.id}#${spec.cacheKey}'),
          position: amaps.LatLng(p.position.latitude, p.position.longitude),
          icon: customIcon,
          anchor: spec.anchor,
          zIndex: _zIndexFor(p.kind),
          infoWindow: amaps.InfoWindow(title: p.label, snippet: p.subtitle),
          onTap: p.onTap,
        ),
      );
    }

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
              width: 56,
              height: 44,
              child: GestureDetector(
                onTap: p.onTap,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      p.kind == RaceMapPinKind.mark
                          ? Icons.circle
                          : Icons.sailing,
                      color: p.isStale ? Colors.grey : p.color,
                      size: 20,
                    ),
                    Text(
                      p.shortLabel ?? p.label,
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
