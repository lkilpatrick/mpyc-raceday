import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mpyc_raceday/core/club_settings_store.dart';
import 'package:mpyc_raceday/shared/services/audit_service.dart';
import 'package:raceday_domain/data.dart' show AuditEntry;

class SystemSettingsPage extends StatefulWidget {
  const SystemSettingsPage({super.key});

  @override
  State<SystemSettingsPage> createState() => _SystemSettingsPageState();
}

class _SystemSettingsPageState extends State<SystemSettingsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 7, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Text('System Settings',
              style: Theme.of(context).textTheme.headlineSmall),
        ),
        TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Clubspot'),
            Tab(text: 'Notifications'),
            Tab(text: 'Weather'),
            Tab(text: 'Race'),
            Tab(text: 'Users'),
            Tab(text: 'Data'),
            Tab(text: 'Audit Log'),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: const [
              _ClubspotTab(),
              _NotificationsTab(),
              _WeatherSettingsTab(),
              _RaceSettingsTab(),
              _UserManagementTab(),
              _DataManagementTab(),
              AuditLogTab(),
            ],
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════
// Tab 1 — Clubspot Integration
// ═══════════════════════════════════════════════════════

class _ClubspotTab extends StatefulWidget {
  const _ClubspotTab();

  @override
  State<_ClubspotTab> createState() => _ClubspotTabState();
}

class _ClubspotTabState extends State<_ClubspotTab> {
  final _apiKeyCtrl = TextEditingController();
  final _clubIdCtrl = TextEditingController();
  bool _loading = true;
  bool _keySaved = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final d = await ClubSettingsStore().integration('clubspot');
      _keySaved = d['apiKeySet'] == true;
      _clubIdCtrl.text = d['clubspotClubId'] as String? ?? '';
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final store = ClubSettingsStore();
    final key = _apiKeyCtrl.text.trim();
    try {
      if (key.isNotEmpty) await store.setSecret('clubspot', key);
      _keySaved = _keySaved || key.isNotEmpty;
      await store.setIntegration('clubspot', {
        'apiKeySet': _keySaved,
        'clubspotClubId': _clubIdCtrl.text.trim(),
        'syncSchedule': 'manual',
      });
      _apiKeyCtrl.clear();
      unawaited(AuditService().log(
        action: 'update_settings',
        entityType: 'integration',
        entityId: 'clubspot',
        category: 'settings',
        details: {'clubspotClubId': _clubIdCtrl.text.trim()},
      ));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save Clubspot settings.')),
        );
      }
      return;
    }
    if (mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Clubspot settings saved')),
      );
    }
  }

  @override
  void dispose() {
    _apiKeyCtrl.dispose();
    _clubIdCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());

    final needsSetup = !_keySaved || _clubIdCtrl.text.trim().isEmpty;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (needsSetup) ...[
            Card(
              color: Colors.amber.shade50,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber, color: Colors.amber.shade800),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Connect Clubspot when ready',
                              style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.amber.shade900)),
                          const SizedBox(height: 4),
                          const Text(
                            'Email sign-in works without Clubspot. '
                            'Request an API key and club ID from Clubspot support.',
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          const Text('Clubspot API Integration',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 12),
          SizedBox(
            width: 500,
            child: TextField(
              controller: _apiKeyCtrl,
              obscureText: true,
              decoration: InputDecoration(
                labelText: 'API Key',
                border: const OutlineInputBorder(),
                helperText: _keySaved
                    ? 'A key is saved (hidden). Enter a new one to replace it.'
                    : 'Saved in Supabase Vault. The app cannot read it back.',
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 300,
            child: TextField(
              controller: _clubIdCtrl,
              decoration: const InputDecoration(
                labelText: 'Club ID',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            'Imports are manual. Review each preview before saving any roster changes.',
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              FilledButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save),
                label: const Text('Save'),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: () => context.go('/sync-dashboard'),
                icon: const Icon(Icons.sync),
                label: const Text('Preview roster'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════
// Tab 2 — Notification Settings
// ═══════════════════════════════════════════════════════

class _NotificationsTab extends StatefulWidget {
  const _NotificationsTab();

  @override
  State<_NotificationsTab> createState() => _NotificationsTabState();
}

class _NotificationsTabState extends State<_NotificationsTab> {
  final _twilioSidCtrl = TextEditingController();
  final _twilioTokenCtrl = TextEditingController();
  final _twilioFromCtrl = TextEditingController();
  bool _loading = true;
  final Map<String, bool> _triggers = {
    'courseSelected': true,
    'incidentReported': true,
    'hearingScheduled': true,
    'maintenanceCritical': true,
    'crewAssigned': true,
  };

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final store = ClubSettingsStore();
      final twilio = await store.integration('twilio');
      _twilioSidCtrl.text = twilio['accountSid'] as String? ?? '';
      _twilioFromCtrl.text = twilio['from'] as String? ?? '';
      final d = await store.get('notifications');
      final t = d['triggers'] as Map? ?? const {};
      for (final key in _triggers.keys) {
        _triggers[key] = t[key] as bool? ?? true;
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final store = ClubSettingsStore();
    final token = _twilioTokenCtrl.text.trim();
    if (token.isNotEmpty) await store.setSecret('twilio', token);
    await store.setIntegration('twilio', {
      'accountSid': _twilioSidCtrl.text.trim(),
      'from': _twilioFromCtrl.text.trim(),
    });
    await store.set('notifications', {'triggers': _triggers});
    _twilioTokenCtrl.clear();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Notification settings saved')),
      );
    }
  }

  @override
  void dispose() {
    _twilioSidCtrl.dispose();
    _twilioTokenCtrl.dispose();
    _twilioFromCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Twilio Configuration',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 12),
          SizedBox(
            width: 500,
            child: TextField(
              controller: _twilioSidCtrl,
              decoration: const InputDecoration(
                labelText: 'Account SID',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 500,
            child: TextField(
              controller: _twilioTokenCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Auth Token',
                helperText: 'Saved to the vault and never shown; leave blank to keep',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 300,
            child: TextField(
              controller: _twilioFromCtrl,
              decoration: const InputDecoration(
                labelText: 'From Number',
                border: OutlineInputBorder(),
                hintText: '+1XXXXXXXXXX',
              ),
            ),
          ),
          const SizedBox(height: 20),
          const Text('Notification Triggers',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 8),
          ..._triggers.entries.map((e) {
            final label = switch (e.key) {
              'courseSelected' => 'Course Selected',
              'incidentReported' => 'Incident Reported',
              'hearingScheduled' => 'Hearing Scheduled',
              'maintenanceCritical' => 'Critical Maintenance',
              'crewAssigned' => 'Crew Assigned',
              _ => e.key,
            };
            return SwitchListTile(
              title: Text(label),
              value: e.value,
              onChanged: (v) => setState(() => _triggers[e.key] = v),
            );
          }),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════
// Tab 3 — Weather Settings
// ═══════════════════════════════════════════════════════

class _WeatherSettingsTab extends StatefulWidget {
  const _WeatherSettingsTab();

  @override
  State<_WeatherSettingsTab> createState() => _WeatherSettingsTabState();
}

class _WeatherSettingsTabState extends State<_WeatherSettingsTab> {
  double _windAlertThreshold = 25;
  int _pollingMinutes = 15;
  String _units = 'imperial';
  final _ambientDashboardCtrl = TextEditingController();
  final _ambientNameCtrl = TextEditingController();
  final _nwsStationsCtrl = TextEditingController();
  final _coopsStationCtrl = TextEditingController();
  final _wuStationsCtrl = TextEditingController();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _ambientDashboardCtrl.dispose();
    _ambientNameCtrl.dispose();
    _nwsStationsCtrl.dispose();
    _coopsStationCtrl.dispose();
    _wuStationsCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final d = await ClubSettingsStore().get('weather');
      _windAlertThreshold = (d['windAlertThreshold'] as num?)?.toDouble() ?? 25;
      _pollingMinutes = (d['pollingMinutes'] as num?)?.toInt() ?? 15;
      _units = d['units'] as String? ?? 'imperial';
      _ambientDashboardCtrl.text = d['ambientDashboardId'] as String? ?? '';
      _ambientNameCtrl.text = d['ambientStationName'] as String? ?? '';
      _nwsStationsCtrl.text = d['nwsStations'] as String? ?? '';
      _coopsStationCtrl.text = d['coopsStationId'] as String? ?? '';
      _wuStationsCtrl.text = d['wuStations'] as String? ?? '';
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final payload = <String, Object?>{
      'windAlertThreshold': _windAlertThreshold,
      'pollingMinutes': _pollingMinutes,
      'units': _units,
      'ambientDashboardId': _ambientDashboardCtrl.text.trim(),
      'ambientStationName': _ambientNameCtrl.text.trim(),
      'nwsStations': _nwsStationsCtrl.text.trim(),
      'coopsStationId': _coopsStationCtrl.text.trim(),
      'wuStations': _wuStationsCtrl.text.trim(),
    };
    await ClubSettingsStore().set('weather', payload);
    unawaited(AuditService().log(
      action: 'update_settings',
      entityType: 'club_settings',
      entityId: 'weather',
      category: 'settings',
      details: payload,
    ));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Weather settings saved')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Weather Alert Thresholds',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 12),
          Text('Wind Alert: ${_windAlertThreshold.toStringAsFixed(0)} kts'),
          Slider(
            value: _windAlertThreshold,
            min: 10,
            max: 50,
            divisions: 40,
            label: '${_windAlertThreshold.toStringAsFixed(0)} kts',
            onChanged: (v) => setState(() => _windAlertThreshold = v),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 200,
            child: DropdownButtonFormField<int>(
              // ignore: deprecated_member_use
              value: _pollingMinutes,
              decoration: const InputDecoration(
                labelText: 'Polling Interval',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 5, child: Text('5 minutes')),
                DropdownMenuItem(value: 10, child: Text('10 minutes')),
                DropdownMenuItem(value: 15, child: Text('15 minutes')),
                DropdownMenuItem(value: 30, child: Text('30 minutes')),
                DropdownMenuItem(value: 60, child: Text('60 minutes')),
              ],
              onChanged: (v) => setState(() => _pollingMinutes = v ?? 15),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 200,
            child: DropdownButtonFormField<String>(
              // ignore: deprecated_member_use
              value: _units,
              decoration: const InputDecoration(
                labelText: 'Units',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'imperial', child: Text('Imperial (°F, kts)')),
                DropdownMenuItem(value: 'metric', child: Text('Metric (°C, m/s)')),
              ],
              onChanged: (v) => setState(() => _units = v ?? 'imperial'),
            ),
          ),
          const SizedBox(height: 24),
          const Text('Weather Stations',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 4),
          Text(
            'Configure local weather feeds for this club. Leave blank to use deployment defaults.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 420,
            child: TextField(
              controller: _ambientDashboardCtrl,
              decoration: const InputDecoration(
                labelText: 'Ambient Weather Dashboard ID',
                hintText: 'e.g. c9abd46f417ec863a55314fa860ddec2',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 420,
            child: TextField(
              controller: _ambientNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Primary Station Display Name',
                hintText: 'e.g. Club Weather Station',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 420,
            child: TextField(
              controller: _nwsStationsCtrl,
              decoration: const InputDecoration(
                labelText: 'NWS / Airport Station IDs (comma-separated)',
                hintText: 'e.g. KMRY, KOAR',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 420,
            child: TextField(
              controller: _coopsStationCtrl,
              decoration: const InputDecoration(
                labelText: 'NOAA CO-OPS Tide Station ID',
                hintText: 'e.g. 9413450',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 420,
            child: TextField(
              controller: _wuStationsCtrl,
              decoration: const InputDecoration(
                labelText: 'Weather Underground Station IDs (comma-separated)',
                hintText: 'e.g. KCAMONTE115, KCAPACIF27',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════
// Tab 4 — Race Settings
// ═══════════════════════════════════════════════════════

class _RaceSettingsTab extends StatefulWidget {
  const _RaceSettingsTab();

  @override
  State<_RaceSettingsTab> createState() => _RaceSettingsTabState();
}

class _RaceSettingsTabState extends State<_RaceSettingsTab> {
  String _handicapSystem = 'PHRF';
  String _timingPrecision = 'seconds';
  int _startSequenceMinutes = 5;
  final _clubNameCtrl = TextEditingController();
  final _shortNameCtrl = TextEditingController();
  final _mapLatCtrl = TextEditingController();
  final _mapLonCtrl = TextEditingController();
  final _mapZoomCtrl = TextEditingController();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _clubNameCtrl.dispose();
    _shortNameCtrl.dispose();
    _mapLatCtrl.dispose();
    _mapLonCtrl.dispose();
    _mapZoomCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final store = ClubSettingsStore();
      final d = await store.get('race');
      _handicapSystem = d['handicapSystem'] as String? ?? 'PHRF';
      _timingPrecision = d['timingPrecision'] as String? ?? 'seconds';
      _startSequenceMinutes = (d['startSequenceMinutes'] as num?)?.toInt() ?? 5;
      final lat = (d['mapCenterLat'] as num?)?.toDouble();
      final lon = (d['mapCenterLon'] as num?)?.toDouble();
      final zoom = (d['mapDefaultZoom'] as num?)?.toDouble();
      _mapLatCtrl.text = lat != null ? lat.toString() : '';
      _mapLonCtrl.text = lon != null ? lon.toString() : '';
      _mapZoomCtrl.text = zoom != null ? zoom.toString() : '';

      final b = await store.get('branding');
      _clubNameCtrl.text = b['clubName'] as String? ?? '';
      _shortNameCtrl.text = b['shortName'] as String? ?? '';
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    final store = ClubSettingsStore();
    final lat = double.tryParse(_mapLatCtrl.text.trim());
    final lon = double.tryParse(_mapLonCtrl.text.trim());
    final zoom = double.tryParse(_mapZoomCtrl.text.trim());
    final racePayload = <String, Object?>{
      'handicapSystem': _handicapSystem,
      'timingPrecision': _timingPrecision,
      'startSequenceMinutes': _startSequenceMinutes,
      'mapCenterLat': ?lat,
      'mapCenterLon': ?lon,
      'mapDefaultZoom': ?zoom,
    };
    await store.set('race', racePayload);

    final clubName = _clubNameCtrl.text.trim();
    final shortName = _shortNameCtrl.text.trim();
    if (clubName.isNotEmpty || shortName.isNotEmpty) {
      await store.set('branding', {
        if (clubName.isNotEmpty) 'clubName': clubName,
        if (shortName.isNotEmpty) 'shortName': shortName,
      });
    }

    unawaited(AuditService().log(
      action: 'update_settings',
      entityType: 'club_settings',
      entityId: 'race',
      category: 'settings',
      details: {
        ...racePayload,
        if (clubName.isNotEmpty) 'clubName': clubName,
        if (shortName.isNotEmpty) 'shortName': shortName,
      },
    ));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Club & race settings saved')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Race Configuration',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 12),
          SizedBox(
            width: 300,
            child: DropdownButtonFormField<String>(
              // ignore: deprecated_member_use
              value: _handicapSystem,
              decoration: const InputDecoration(
                labelText: 'Handicap System',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'PHRF', child: Text('PHRF')),
                DropdownMenuItem(value: 'IRC', child: Text('IRC')),
                DropdownMenuItem(value: 'ORC', child: Text('ORC')),
                DropdownMenuItem(value: 'one-design', child: Text('One Design')),
              ],
              onChanged: (v) => setState(() => _handicapSystem = v ?? 'PHRF'),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 300,
            child: DropdownButtonFormField<String>(
              // ignore: deprecated_member_use
              value: _timingPrecision,
              decoration: const InputDecoration(
                labelText: 'Timing Precision',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'seconds', child: Text('Seconds')),
                DropdownMenuItem(value: 'tenths', child: Text('Tenths of a second')),
                DropdownMenuItem(value: 'hundredths', child: Text('Hundredths')),
              ],
              onChanged: (v) =>
                  setState(() => _timingPrecision = v ?? 'seconds'),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 300,
            child: DropdownButtonFormField<int>(
              // ignore: deprecated_member_use
              value: _startSequenceMinutes,
              decoration: const InputDecoration(
                labelText: 'Start Sequence',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 3, child: Text('3-minute')),
                DropdownMenuItem(value: 5, child: Text('5-minute')),
                DropdownMenuItem(value: 10, child: Text('10-minute')),
              ],
              onChanged: (v) =>
                  setState(() => _startSequenceMinutes = v ?? 5),
            ),
          ),
          const SizedBox(height: 24),
          const Text('Club Identity',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 4),
          Text(
            'Overrides the displayed club name and short abbreviation across web and mobile.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 360,
            child: TextField(
              controller: _clubNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Club Full Name',
                hintText: 'e.g. Monterey Peninsula Yacht Club',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 240,
            child: TextField(
              controller: _shortNameCtrl,
              decoration: const InputDecoration(
                labelText: 'Club Short Name',
                hintText: 'e.g. MPYC',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          const SizedBox(height: 24),
          const Text('Race Area Map Defaults',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 4),
          Text(
            'Default map center and zoom used before marks are placed.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              SizedBox(
                width: 180,
                child: TextField(
                  controller: _mapLatCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Center Latitude',
                    hintText: 'e.g. 36.625',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              SizedBox(
                width: 180,
                child: TextField(
                  controller: _mapLonCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Center Longitude',
                    hintText: 'e.g. -121.89',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              SizedBox(
                width: 140,
                child: TextField(
                  controller: _mapZoomCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Default Zoom',
                    hintText: 'e.g. 13.0',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.save),
            label: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════
// Tab 5 — User Management (link to Members)
// ═══════════════════════════════════════════════════════

class _UserManagementTab extends StatelessWidget {
  const _UserManagementTab();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.people, size: 64, color: Colors.grey),
          const SizedBox(height: 12),
          const Text('User and role management is handled in the Members page.'),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => context.go('/members'),
            icon: const Icon(Icons.open_in_new),
            label: const Text('Open Member Management'),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════
// Tab 6 — Data Management
// ═══════════════════════════════════════════════════════

class _DataManagementTab extends StatelessWidget {
  const _DataManagementTab();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Data Management',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.download),
              title: const Text('Export All Data'),
              subtitle: const Text(
                  'Download all club data as JSON'),
              trailing: const Tooltip(
                message: 'Not available yet',
                child: OutlinedButton(
                  onPressed: null,
                  child: Text('Export (soon)'),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            child: ListTile(
              leading: const Icon(Icons.upload),
              title: const Text('Import Historical Data'),
              subtitle: const Text('Upload JSON to restore or migrate data'),
              trailing: const Tooltip(
                message: 'Not available yet',
                child: OutlinedButton(
                  onPressed: null,
                  child: Text('Import (soon)'),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Card(
            color: Colors.red.shade50,
            child: ListTile(
              leading: Icon(Icons.delete_forever, color: Colors.red.shade700),
              title: Text('Purge Old Data',
                  style: TextStyle(color: Colors.red.shade700)),
              subtitle: const Text(
                  'Remove data older than selected date (irreversible)'),
              trailing: const Tooltip(
                message: 'Not available yet',
                child: OutlinedButton(
                  onPressed: null,
                  child: Text('Purge (soon)'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class AuditLogTab extends StatefulWidget {
  const AuditLogTab({super.key, this.auditStream});

  /// Optional stream override for tests.
  final Stream<List<AuditEntry>>? auditStream;

  @override
  State<AuditLogTab> createState() => _AuditLogTabState();
}

class _AuditLogTabState extends State<AuditLogTab> {
  String _actionFilter = 'all';

  static const _filters = [
    ('all', 'All Actions'),
    ('race', 'Race Control'),
    ('timing', 'Finishes / Timing'),
    ('checkin', 'Check-Ins'),
    ('checklist', 'Checklists'),
    ('course', 'Courses'),
    ('fleet', 'Boats / Fleets'),
    ('crew', 'Crew / Events'),
    ('incident', 'Protests / Incidents'),
    ('maintenance', 'Maintenance'),
    ('member', 'Members / Roles'),
    ('settings', 'Settings'),
    ('weather', 'Weather'),
    ('sync', 'Sync'),
  ];

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              DropdownButton<String>(
                value: _actionFilter,
                items: _filters
                    .map((f) => DropdownMenuItem(
                        value: f.$1, child: Text(f.$2)))
                    .toList(),
                onChanged: (v) =>
                    setState(() => _actionFilter = v ?? 'all'),
              ),
              const Spacer(),
              Text(
                'Showing latest 500 entries',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<List<AuditEntry>>(
            stream: _auditStream,
            builder: (context, snap) {
              if (snap.hasError) {
                return Center(
                  child: Text(
                    'Unable to load audit log: ${snap.error}',
                    style: const TextStyle(color: Colors.red),
                  ),
                );
              }
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              final docs = (snap.data ?? const <AuditEntry>[])
                  .where(
                    (e) =>
                        _actionFilter == 'all' || e.category == _actionFilter,
                  )
                  .toList();
              if (docs.isEmpty) {
                return const Center(child: Text('No audit log entries'));
              }
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SingleChildScrollView(
                  child: DataTable(
                    columnSpacing: 24,
                    headingRowColor: WidgetStateProperty.all(
                        Colors.grey.shade100),
                    columns: const [
                      DataColumn(label: Text('Time')),
                      DataColumn(label: Text('User')),
                      DataColumn(label: Text('Action')),
                      DataColumn(label: Text('Entity')),
                      DataColumn(label: Text('Details')),
                    ],
                    rows: docs.map((d) {
                      final ts = d.createdAt;
                      final timeStr = ts != null
                          ? DateFormat('MMM d, h:mm a').format(ts.toLocal())
                          : '';
                      final userName = d.userName.isNotEmpty
                          ? d.userName
                          : (d.userId ?? '');
                      final action = d.action;
                      final entityType = d.entityType ?? '';
                      final entityId = d.entityId ?? '';
                      final details = d.details;
                      final detailStr = _formatDetails(details);

                      return DataRow(cells: [
                        DataCell(Text(timeStr,
                            style: const TextStyle(fontSize: 12))),
                        DataCell(Text(userName,
                            style: const TextStyle(fontSize: 12))),
                        DataCell(_actionChip(action)),
                        DataCell(Text(
                          entityType.isNotEmpty
                              ? '$entityType${entityId.isNotEmpty ? ' ($entityId)' : ''}'
                              : '',
                          style: TextStyle(
                              fontSize: 12, color: Colors.grey[600]),
                          overflow: TextOverflow.ellipsis,
                        )),
                        DataCell(SizedBox(
                          width: 350,
                          child: Text(
                            detailStr,
                            style: const TextStyle(fontSize: 12),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 2,
                          ),
                        )),
                      ]);
                    }).toList(),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _actionChip(String action) {
    // Database-trigger actions look like "race_event.status_changed".
    final verb = action.contains('.') ? action.split('.').last : action;
    final color = switch (verb) {
      final String a when a.startsWith('create') || a.startsWith('save') =>
        Colors.green,
      final String a when a.startsWith('update') || a.startsWith('assign') =>
        Colors.blue,
      final String a when a.startsWith('status') => Colors.orange,
      final String a when a.startsWith('delete') || a.startsWith('deactivate') =>
        Colors.red,
      final String a when a.contains('role') => Colors.purple,
      final String a when a.contains('sync') || a.startsWith('import') =>
        Colors.teal,
      _ => Colors.grey,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withAlpha(25),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withAlpha(80)),
      ),
      child: Text(
        action.replaceAll('_', ' '),
        style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }

  String _formatDetails(dynamic details) => formatAuditDetails(details);

  late final Stream<List<AuditEntry>> _auditStream =
      widget.auditStream ?? ClubSettingsStore().watchAudit(limit: 500);

}

/// One-line summary of an audit entry's details for the log table.
/// Database-trigger entries carry `label` and `changes` ({field: {from, to}}
/// or {field: {changed: true}} for redacted personal/secret values).
String formatAuditDetails(dynamic details) {
  if (details == null) return '';
  if (details is String) return details;
  if (details is! Map) return details.toString();
  String show(dynamic v) {
    if (v == null) return '–';
    if (v is List) return v.join(', ');
    final s = v.toString();
    return s.length > 40 ? '${s.substring(0, 37)}...' : s;
  }

  final parts = <String>[];
  final label = details['label'];
  if (label is String && label.isNotEmpty) parts.add(label);
  if (details['is_demo'] == true) parts.add('[demo]');
  final changes = details['changes'];
  if (changes is Map) {
    for (final e in changes.entries) {
      final c = e.value;
      if (c is Map && c['changed'] == true) {
        parts.add('${e.key} changed');
      } else if (c is Map) {
        parts.add('${e.key}: ${show(c['from'])} → ${show(c['to'])}');
      }
    }
  }
  for (final e in details.entries) {
    if (const {'label', 'is_demo', 'changes', 'event_id'}.contains(e.key)) {
      continue;
    }
    if (e.value == null || e.value.toString().isEmpty) continue;
    parts.add('${e.key}: ${e.value}');
  }
  return parts.join(', ');
}
