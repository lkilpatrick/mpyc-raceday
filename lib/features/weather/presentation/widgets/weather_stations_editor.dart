import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mpyc_raceday/core/app_config.dart';
import 'package:mpyc_raceday/core/club_settings_store.dart';
import 'package:mpyc_raceday/shared/services/audit_service.dart';

/// Editable configuration for a single club weather station stored in
/// `club_settings` under key `'weather'` -> `stations: [...]`.
class WeatherStationConfig {
  const WeatherStationConfig({
    required this.id,
    required this.name,
    required this.type,
    this.lat,
    this.lon,
    this.distanceMi = 0,
    this.isPrimary = false,
    this.dashboardId,
  });

  final String id;
  final String name;

  /// One of: 'ambient', 'nws', 'coops', 'wunderground'.
  final String type;
  final double? lat;
  final double? lon;
  final double distanceMi;
  final bool isPrimary;
  final String? dashboardId;

  WeatherStationConfig copyWith({
    String? id,
    String? name,
    String? type,
    double? lat,
    double? lon,
    double? distanceMi,
    bool? isPrimary,
    String? dashboardId,
  }) => WeatherStationConfig(
    id: id ?? this.id,
    name: name ?? this.name,
    type: type ?? this.type,
    lat: lat ?? this.lat,
    lon: lon ?? this.lon,
    distanceMi: distanceMi ?? this.distanceMi,
    isPrimary: isPrimary ?? this.isPrimary,
    dashboardId: dashboardId ?? this.dashboardId,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'type': type,
    'lat': ?lat,
    'lon': ?lon,
    'distanceMi': distanceMi,
    'isPrimary': isPrimary,
    if (dashboardId != null && dashboardId!.isNotEmpty)
      'dashboardId': dashboardId,
  };

  factory WeatherStationConfig.fromJson(Map<Object?, Object?> json) =>
      WeatherStationConfig(
        id: (json['id'] as String? ?? '').trim(),
        name: (json['name'] as String? ?? '').trim(),
        type: (json['type'] as String? ?? 'nws').trim().toLowerCase(),
        lat: (json['lat'] as num?)?.toDouble(),
        lon: (json['lon'] as num?)?.toDouble(),
        distanceMi: (json['distanceMi'] as num?)?.toDouble() ?? 0,
        isPrimary: json['isPrimary'] == true,
        dashboardId: (json['dashboardId'] as String?)?.trim(),
      );

  /// Default stations for Monterey Peninsula Yacht Club.
  static const List<WeatherStationConfig> mpycDefaults = [
    WeatherStationConfig(
      id: 'MPYC_AMBIENT',
      name: 'MPYC Weather Station',
      type: 'ambient',
      lat: 36.602151,
      lon: -121.889857,
      distanceMi: 0.0,
      isPrimary: true,
      dashboardId: 'c9abd46f417ec863a55314fa860ddec2',
    ),
    WeatherStationConfig(
      id: 'KMRY',
      name: 'Monterey Regional Airport',
      type: 'nws',
      lat: 36.59047,
      lon: -121.84875,
      distanceMi: 2.7,
    ),
    WeatherStationConfig(
      id: 'KOAR',
      name: 'Marina Municipal / Fort Ord',
      type: 'nws',
      lat: 36.68,
      lon: -121.77,
      distanceMi: 8.8,
    ),
    WeatherStationConfig(
      id: '9413450',
      name: 'Monterey Harbor (NOAA Tide)',
      type: 'coops',
      lat: 36.60889,
      lon: -121.89139,
      distanceMi: 0.0,
    ),
    WeatherStationConfig(
      id: 'KCAMONTE115',
      name: 'MPYC',
      type: 'wunderground',
      lat: 36.601,
      lon: -121.891,
      distanceMi: 0.6,
    ),
    WeatherStationConfig(
      id: 'KCAMONTE140',
      name: 'Vorticity / Old Town',
      type: 'wunderground',
      lat: 36.600,
      lon: -121.894,
      distanceMi: 0.7,
    ),
    WeatherStationConfig(
      id: 'KCAPACIF27',
      name: 'Lovers Point',
      type: 'wunderground',
      lat: 36.626,
      lon: -121.916,
      distanceMi: 1.8,
    ),
    WeatherStationConfig(
      id: 'KCASEASI10',
      name: 'Sand City',
      type: 'wunderground',
      lat: 36.621,
      lon: -121.849,
      distanceMi: 2.4,
    ),
    WeatherStationConfig(
      id: 'KCAMONTE4',
      name: 'Monte Vista',
      type: 'wunderground',
      lat: 36.588,
      lon: -121.870,
      distanceMi: 2.2,
    ),
    WeatherStationConfig(
      id: 'KCAPACIF126',
      name: 'Asilomar / Pacific Grove',
      type: 'wunderground',
      lat: 36.622,
      lon: -121.937,
      distanceMi: 2.8,
    ),
    WeatherStationConfig(
      id: 'KCASEASI29',
      name: 'Seaside High School',
      type: 'wunderground',
      lat: 36.624,
      lon: -121.847,
      distanceMi: 3.0,
    ),
    WeatherStationConfig(
      id: 'KCACARME151',
      name: 'Hudson Meadow / Pt. Lobos',
      type: 'wunderground',
      lat: 36.522,
      lon: -121.945,
      distanceMi: 6.5,
    ),
  ];

  /// Parses `stations` from a `club_settings` `'weather'` document, also
  /// migrating legacy flat keys (`ambientDashboardId`, `nwsStations`, etc.).
  static List<WeatherStationConfig> parseFromSettings(
    Map<String, Object?> doc,
  ) {
    final rawList = doc['stations'];
    if (rawList is List && rawList.isNotEmpty) {
      return rawList
          .whereType<Map<Object?, Object?>>()
          .map(WeatherStationConfig.fromJson)
          .where((s) => s.id.isNotEmpty)
          .toList();
    }

    final migrated = <WeatherStationConfig>[];
    final dash = (doc['ambientDashboardId'] as String? ?? '').trim();
    if (dash.isNotEmpty) {
      migrated.add(
        WeatherStationConfig(
          id: (doc['ambientStationId'] as String? ?? 'CLUB_AMBIENT').trim(),
          name:
              (doc['ambientStationName'] as String? ?? 'Club Weather Station')
                  .trim(),
          type: 'ambient',
          isPrimary: true,
          dashboardId: dash,
        ),
      );
    }
    List<String> splitIds(Object? v) => (v is String ? v : '')
        .split(RegExp(r'[\s,;]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    for (final id in splitIds(doc['nwsStations'])) {
      migrated.add(WeatherStationConfig(id: id, name: id, type: 'nws'));
    }
    for (final id in splitIds(doc['coopsStationId'])) {
      migrated.add(
        WeatherStationConfig(id: id, name: 'NOAA Tide ($id)', type: 'coops'),
      );
    }
    for (final id in splitIds(doc['wuStations'])) {
      migrated.add(
        WeatherStationConfig(id: id, name: id, type: 'wunderground'),
      );
    }
    return migrated;
  }
}

/// Reusable CRUD editor for club weather stations.
///
/// Used on both the Current Weather page ("Manage Stations") and in
/// Admin -> System Settings -> Weather.
class WeatherStationsEditor extends StatefulWidget {
  const WeatherStationsEditor({
    super.key,
    this.initialStations,
    this.onSaveStations,
    this.onSaved,
    this.auditService,
    this.shrinkWrap = false,
  });

  /// Optional preloaded stations (for tests or parent-managed state).
  final List<WeatherStationConfig>? initialStations;

  /// Optional save handler override (for tests).
  final Future<void> Function(List<WeatherStationConfig> stations)?
  onSaveStations;

  /// Callback invoked after stations are persisted cleanly.
  final VoidCallback? onSaved;
  final AuditService? auditService;
  final bool shrinkWrap;

  @override
  State<WeatherStationsEditor> createState() => _WeatherStationsEditorState();
}

class _WeatherStationsEditorState extends State<WeatherStationsEditor> {
  List<WeatherStationConfig> _stations = [];
  Map<String, Object?> _rawDoc = const {};
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialStations != null) {
      _stations = List.of(widget.initialStations!);
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final doc = await ClubSettingsStore().get('weather');
      _rawDoc = Map<String, Object?>.from(doc);
      _stations = WeatherStationConfig.parseFromSettings(doc);
    } catch (e) {
      _error = 'Could not load weather stations: $e';
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _persist(List<WeatherStationConfig> next) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (widget.onSaveStations != null) {
        await widget.onSaveStations!(next);
      } else {
        final payload = <String, Object?>{
          ..._rawDoc,
          'stations': next.map((s) => s.toJson()).toList(),
        };
        await ClubSettingsStore().set('weather', payload);
        _rawDoc = payload;
      }
      final audit = widget.auditService ?? AuditService();
      unawaited(
        audit.log(
          action: 'update_settings',
          entityType: 'club_settings',
          entityId: 'weather',
          category: 'settings',
          details: {'stationCount': next.length},
        ),
      );
      if (!mounted) return;
      setState(() {
        _stations = next;
        _saving = false;
      });
      widget.onSaved?.call();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved ${next.length} weather station(s)'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Save failed: $e';
      });
    }
  }

  Future<void> _openStationDialog({int? editIndex}) async {
    final existing = editIndex != null ? _stations[editIndex] : null;
    final idCtrl = TextEditingController(text: existing?.id ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final dashCtrl = TextEditingController(text: existing?.dashboardId ?? '');
    final latCtrl = TextEditingController(
      text: existing?.lat != null ? '${existing!.lat}' : '',
    );
    final lonCtrl = TextEditingController(
      text: existing?.lon != null ? '${existing!.lon}' : '',
    );
    final distCtrl = TextEditingController(
      text: existing != null ? '${existing.distanceMi}' : '0',
    );
    var type = existing?.type ?? 'nws';
    var isPrimary = existing?.isPrimary ?? false;
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<WeatherStationConfig>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            existing == null ? 'Add Weather Station' : 'Edit Weather Station',
          ),
          content: SizedBox(
            width: 460,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: type,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Station Type',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'ambient',
                          child: Text('AmbientWeather (Club Station)'),
                        ),
                        DropdownMenuItem(
                          value: 'nws',
                          child: Text('NOAA NWS / Airport (METAR)'),
                        ),
                        DropdownMenuItem(
                          value: 'coops',
                          child: Text('NOAA CO-OPS (Tide / Water Temp)'),
                        ),
                        DropdownMenuItem(
                          value: 'wunderground',
                          child: Text('Weather Underground (PWS)'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) setDialogState(() => type = v);
                      },
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: idCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Station ID *',
                        hintText: 'e.g. KMRY, 9413450, KCAMONTE115',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Display Name *',
                        hintText: 'e.g. Harbor Wind Station',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
                    ),
                    if (type == 'ambient') ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: dashCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Ambient Dashboard ID *',
                          hintText: 'e.g. c9abd46f417ec863a55314fa860ddec2',
                          border: OutlineInputBorder(),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Required for AmbientWeather'
                            : null,
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: latCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Latitude',
                              hintText: '36.602',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextFormField(
                            controller: lonCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Longitude',
                              hintText: '-121.890',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: distCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Distance from Harbor (mi)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Primary wind station'),
                      subtitle: const Text(
                        'Used first for course recommendations & dashboard wind',
                      ),
                      value: isPrimary,
                      onChanged: (v) => setDialogState(() => isPrimary = v),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                Navigator.pop(
                  dialogContext,
                  WeatherStationConfig(
                    id: idCtrl.text.trim(),
                    name: nameCtrl.text.trim(),
                    type: type,
                    lat: double.tryParse(latCtrl.text.trim()),
                    lon: double.tryParse(lonCtrl.text.trim()),
                    distanceMi: double.tryParse(distCtrl.text.trim()) ?? 0,
                    isPrimary: isPrimary,
                    dashboardId: type == 'ambient' ? dashCtrl.text.trim() : null,
                  ),
                );
              },
              child: Text(existing == null ? 'Add' : 'Save'),
            ),
          ],
        ),
      ),
    );

    if (saved == null) return;
    final next = [
      for (var i = 0; i < _stations.length; i++)
        if (i == editIndex)
          saved
        else
          saved.isPrimary
              ? _stations[i].copyWith(isPrimary: false)
              : _stations[i],
      if (editIndex == null) saved,
    ];
    await _persist(next);
  }

  Future<void> _setPrimary(int index) async {
    final next = [
      for (var i = 0; i < _stations.length; i++)
        _stations[i].copyWith(isPrimary: i == index),
    ];
    await _persist(next);
  }

  Future<void> _deleteStation(int index) async {
    final s = _stations[index];
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Remove Station'),
        content: Text('Remove "${s.name}" (${s.id}) from club weather feeds?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final next = List.of(_stations)..removeAt(index);
    await _persist(next);
  }

  static (String, Color) _typeBadge(String type) => switch (type) {
    'ambient' => ('Ambient', Colors.green.shade700),
    'nws' => ('NWS', Colors.blue.shade700),
    'coops' => ('NOAA Tide', Colors.teal.shade700),
    'wunderground' => ('WU', Colors.purple.shade700),
    _ => (type.toUpperCase(), Colors.grey.shade700),
  };

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: widget.shrinkWrap ? MainAxisSize.min : MainAxisSize.max,
      children: [
        Row(
          children: [
            const Text(
              'Weather Stations',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            const SizedBox(width: 8),
            Text(
              '(${_stations.length})',
              style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
            ),
            const Spacer(),
            if (_stations.isEmpty && AppConfig.clubSlug == 'mpyc') ...[
              OutlinedButton.icon(
                onPressed: _saving
                    ? null
                    : () => _persist(WeatherStationConfig.mpycDefaults),
                icon: const Icon(Icons.download, size: 16),
                label: const Text('Load MPYC Defaults'),
              ),
              const SizedBox(width: 8),
            ],
            FilledButton.icon(
              onPressed: _saving ? null : _openStationDialog,
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add Station'),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: const TextStyle(color: Colors.red)),
        ],
        const SizedBox(height: 8),
        if (_stations.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'No custom weather stations configured yet. Click "Add Station" to add AmbientWeather, NOAA NWS, CO-OPS tide, or Weather Underground feeds.',
                style: TextStyle(color: Colors.grey.shade700),
              ),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: widget.shrinkWrap
                ? const NeverScrollableScrollPhysics()
                : null,
            itemCount: _stations.length,
            separatorBuilder: (_, _) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final s = _stations[index];
              final (label, color) = _typeBadge(s.type);
              final coords = (s.lat != null && s.lon != null)
                  ? '${s.lat!.toStringAsFixed(4)}, ${s.lon!.toStringAsFixed(4)}'
                  : 'No coordinates';
              return ListTile(
                dense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 2,
                ),
                leading: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: color.withAlpha(25),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: color.withAlpha(80)),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        s.name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      s.id,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    if (s.isPrimary) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade100,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'PRIMARY',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.amber.shade900,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                subtitle: Text(
                  '$coords · ${s.distanceMi.toStringAsFixed(1)} mi'
                  '${s.dashboardId != null && s.dashboardId!.isNotEmpty ? ' · Dashboard: ${s.dashboardId}' : ''}',
                  style: const TextStyle(fontSize: 12),
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!s.isPrimary && s.type != 'coops')
                      IconButton(
                        tooltip: 'Set as primary station',
                        icon: const Icon(Icons.star_outline, size: 18),
                        onPressed: _saving ? null : () => _setPrimary(index),
                      ),
                    IconButton(
                      tooltip: 'Edit station',
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      onPressed: _saving
                          ? null
                          : () => _openStationDialog(editIndex: index),
                    ),
                    IconButton(
                      tooltip: 'Remove station',
                      icon: const Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: Colors.red,
                      ),
                      onPressed: _saving ? null : () => _deleteStation(index),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
