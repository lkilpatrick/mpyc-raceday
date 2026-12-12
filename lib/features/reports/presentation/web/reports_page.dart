import 'dart:async';
import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:mpyc_raceday/core/backend_providers.dart';
import 'package:mpyc_raceday/core/race_day_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

String _dateOnly(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

String _startIso(DateTime d) =>
    DateTime(d.year, d.month, d.day).toUtc().toIso8601String();

String _endIso(DateTime d) =>
    DateTime(d.year, d.month, d.day, 23, 59, 59, 999).toUtc().toIso8601String();

DateTime? _parseDate(dynamic v) =>
    v is String ? DateTime.tryParse(v) : (v is DateTime ? v : null);

bool _isChecklistDone(String status) =>
    status == 'signed_off' ||
    status == 'completed_pending_signoff' ||
    status == 'completed';

bool _isMaintResolved(String status) =>
    status == 'completed' ||
    status == 'deferred' ||
    status == 'resolved' ||
    status == 'closed';

class ReportsPage extends ConsumerStatefulWidget {
  const ReportsPage({super.key});

  @override
  ConsumerState<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends ConsumerState<ReportsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  int _currentTabIndex = 0;
  DateTimeRange _dateRange = DateTimeRange(
    start: DateTime(DateTime.now().year, 1, 1),
    end: DateTime.now(),
  );

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 7, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() => _currentTabIndex = _tabController.index);
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final clubId = ref.watch(currentClubIdProvider);
    final db = ref.watch(supabaseClientProvider);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Row(
            children: [
              Text('Reports',
                  style: Theme.of(context).textTheme.headlineSmall),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: _pickDateRange,
                icon: const Icon(Icons.date_range, size: 18),
                label: Text(
                  '${DateFormat.yMMMd().format(_dateRange.start)} – ${DateFormat.yMMMd().format(_dateRange.end)}',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: clubId == null ? null : () => _exportCsv(db, clubId),
                icon: const Icon(Icons.download, size: 18),
                label: const Text('Export CSV', style: TextStyle(fontSize: 12)),
              ),
            ],
          ),
        ),
        TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Season Summary'),
            Tab(text: 'Volunteer Stats'),
            Tab(text: 'Maintenance'),
            Tab(text: 'Fleet Participation'),
            Tab(text: 'Conditions'),
            Tab(text: 'Checklist Compliance'),
            Tab(text: 'Incidents'),
          ],
        ),
        Expanded(
          child: clubId == null
              ? const Center(child: CircularProgressIndicator())
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _SeasonSummaryTab(
                        db: db, clubId: clubId, dateRange: _dateRange),
                    _VolunteerStatsTab(
                        db: db, clubId: clubId, dateRange: _dateRange),
                    _MaintenanceReportTab(
                        db: db, clubId: clubId, dateRange: _dateRange),
                    _FleetParticipationTab(
                        db: db, clubId: clubId, dateRange: _dateRange),
                    _ConditionsAnalysisTab(
                        db: db, clubId: clubId, dateRange: _dateRange),
                    _ChecklistComplianceTab(
                        db: db, clubId: clubId, dateRange: _dateRange),
                    _IncidentSummaryTab(
                        db: db, clubId: clubId, dateRange: _dateRange),
                  ],
                ),
        ),
      ],
    );
  }

  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDateRange: _dateRange,
    );
    if (picked != null) setState(() => _dateRange = picked);
  }

  Future<void> _exportCsv(SupabaseClient db, String clubId) async {
    final tabNames = [
      'Season Summary',
      'Volunteer Stats',
      'Maintenance',
      'Fleet Participation',
      'Conditions',
      'Checklist Compliance',
      'Incidents',
    ];
    final tabName = tabNames[_currentTabIndex];
    final startDate = _dateOnly(_dateRange.start);
    final endDate = _dateOnly(_dateRange.end);
    final buf = StringBuffer();

    try {
      switch (_currentTabIndex) {
        case 0: // Season Summary
          final events = await db
              .from('race_events')
              .select('name, event_date, session_status')
              .eq('club_id', clubId)
              .gte('event_date', startDate)
              .lte('event_date', endDate)
              .order('event_date');
          buf.writeln('Event Name,Date,Status');
          for (final data in events) {
            final dt = _parseDate(data['event_date']);
            buf.writeln(
              '"${data['name'] ?? ''}","${dt != null ? DateFormat.yMMMd().format(dt) : ''}","${data['session_status'] ?? ''}"',
            );
          }
        case 1: // Volunteer Stats
          final rows = await db
              .from('event_crew_slots')
              .select('member_name')
              .eq('club_id', clubId);
          buf.writeln('Volunteer Name,Duty Count');
          final countByMember = <String, int>{};
          for (final row in rows) {
            final name = (row['member_name'] as String?)?.trim();
            if (name == null || name.isEmpty) continue;
            countByMember[name] = (countByMember[name] ?? 0) + 1;
          }
          final sorted = countByMember.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value));
          for (final e in sorted) {
            buf.writeln('"${e.key}",${e.value}');
          }
        case 2: // Maintenance
          final rows = await db
              .from('maintenance_requests')
              .select('title, category, status, priority')
              .eq('club_id', clubId);
          buf.writeln('Title,Category,Status,Priority');
          for (final data in rows) {
            buf.writeln(
              '"${data['title'] ?? ''}","${data['category'] ?? ''}","${data['status'] ?? ''}","${data['priority'] ?? ''}"',
            );
          }
        case 3: // Fleet Participation
          final rows = await db
              .from('boats')
              .select('boat_name, sail_number, boat_class, race_count')
              .eq('club_id', clubId)
              .eq('is_active', true);
          buf.writeln('Boat Name,Sail Number,Class,Race Count');
          for (final data in rows) {
            buf.writeln(
              '"${data['boat_name'] ?? ''}","${data['sail_number'] ?? ''}","${data['boat_class'] ?? ''}",${data['race_count'] ?? 0}',
            );
          }
        case 4: // Conditions
          final results = await Future.wait([
            db
                .from('race_events')
                .select('id, name, event_date')
                .eq('club_id', clubId)
                .gte('event_date', startDate)
                .lte('event_date', endDate)
                .order('event_date'),
            db
                .from('boat_checkins')
                .select('event_id')
                .eq('club_id', clubId)
                .gte('checked_in_at', _startIso(_dateRange.start))
                .lte('checked_in_at', _endIso(_dateRange.end)),
            db
                .from('weather_entries')
                .select('event_id, wind_speed_kts')
                .eq('club_id', clubId)
                .gte('observed_at', _startIso(_dateRange.start))
                .lte('observed_at', _endIso(_dateRange.end)),
          ]);
          final events = results[0];
          final checkins = results[1];
          final weather = results[2];
          final fleetByEvent = <String, int>{};
          for (final c in checkins) {
            final eid = c['event_id'] as String? ?? '';
            fleetByEvent[eid] = (fleetByEvent[eid] ?? 0) + 1;
          }
          final windByEvent = _averageWindByEvent(weather);
          buf.writeln('Event,Date,Wind (kts),Fleet Size');
          for (final data in events) {
            final eid = data['id'] as String? ?? '';
            final dt = _parseDate(data['event_date']);
            final wind = windByEvent[eid];
            buf.writeln(
              '"${data['name'] ?? ''}","${dt != null ? DateFormat.yMMMd().format(dt) : ''}",${wind?.toStringAsFixed(1) ?? ''},${fleetByEvent[eid] ?? 0}',
            );
          }
        case 5: // Checklist Compliance
          final rows = await db
              .from('checklist_completions')
              .select('checklist_name, status, completed_at')
              .eq('club_id', clubId);
          buf.writeln('Checklist,Status,Completed At');
          for (final data in rows) {
            final dt = _parseDate(data['completed_at']);
            buf.writeln(
              '"${data['checklist_name'] ?? ''}","${data['status'] ?? ''}","${dt != null ? DateFormat.yMMMd().format(dt) : ''}"',
            );
          }
        case 6: // Incidents
          final rows = await db
              .from('incidents')
              .select(
                'description, status, reported_by_name, rules_alleged, incident_boats(sail_number)',
              )
              .eq('club_id', clubId);
          buf.writeln('Description,Status,Reporter,Rules Alleged,Boats');
          for (final data in rows) {
            final rules = (data['rules_alleged'] as List?)?.join('; ') ?? '';
            final boats = (data['incident_boats'] as List?)
                    ?.map((b) => '${(b as Map)['sail_number'] ?? ''}')
                    .join('; ') ??
                '';
            buf.writeln(
              '"${(data['description'] ?? '').toString().replaceAll('"', '""')}","${data['status'] ?? ''}","${data['reported_by_name'] ?? ''}","$rules","$boats"',
            );
          }
      }

      final csv = buf.toString();
      final uri = Uri.dataFromString(csv, mimeType: 'text/csv', encoding: utf8);
      unawaited(launchUrl(uri));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$tabName CSV exported')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
    }
  }
}

Map<String, double> _averageWindByEvent(List<Map<String, dynamic>> rows) {
  final sums = <String, double>{};
  final counts = <String, int>{};
  for (final r in rows) {
    final eid = r['event_id'] as String?;
    final wind = (r['wind_speed_kts'] as num?)?.toDouble();
    if (eid == null || eid.isEmpty || wind == null) continue;
    sums[eid] = (sums[eid] ?? 0) + wind;
    counts[eid] = (counts[eid] ?? 0) + 1;
  }
  return {
    for (final e in sums.entries) e.key: e.value / counts[e.key]!,
  };
}

// ═══════════════════════════════════════════════════════
// Tab 1 — Season Summary
// ═══════════════════════════════════════════════════════

class _SeasonSummaryTab extends StatelessWidget {
  const _SeasonSummaryTab({
    required this.db,
    required this.clubId,
    required this.dateRange,
  });
  final SupabaseClient db;
  final String clubId;
  final DateTimeRange dateRange;

  @override
  Widget build(BuildContext context) {
    final startDate = _dateOnly(dateRange.start);
    final endDate = _dateOnly(dateRange.end);
    final startIso = _startIso(dateRange.start);
    final endIso = _endIso(dateRange.end);

    return FutureBuilder<List<List<Map<String, dynamic>>>>(
      future: Future.wait([
        db
            .from('race_events')
            .select('id')
            .eq('club_id', clubId)
            .gte('event_date', startDate)
            .lte('event_date', endDate),
        db
            .from('boat_checkins')
            .select('event_id')
            .eq('club_id', clubId)
            .gte('checked_in_at', startIso)
            .lte('checked_in_at', endIso),
        db
            .from('incidents')
            .select('status')
            .eq('club_id', clubId)
            .gte('reported_at', startIso)
            .lte('reported_at', endIso),
        db
            .from('checklist_completions')
            .select('status')
            .eq('club_id', clubId),
        db
            .from('maintenance_requests')
            .select('status')
            .eq('club_id', clubId),
      ]),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('Failed to load report: ${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final events = snap.data![0];
        final checkins = snap.data![1];
        final incidents = snap.data![2];
        final checklists = snap.data![3];
        final maintenance = snap.data![4];

        final eventCount = events.length;
        final avgFleet = eventCount > 0
            ? (checkins.length / eventCount).toStringAsFixed(1)
            : '0';

        // Fleet size per event for chart
        final fleetByEvent = <String, int>{};
        for (final c in checkins) {
          final eid = c['event_id'] as String? ?? '';
          fleetByEvent[eid] = (fleetByEvent[eid] ?? 0) + 1;
        }

        // Incident status breakdown
        final incidentByStatus = <String, int>{};
        for (final i in incidents) {
          final s = i['status'] as String? ?? 'reported';
          incidentByStatus[s] = (incidentByStatus[s] ?? 0) + 1;
        }

        // Checklist completion status
        int checklistComplete = 0, checklistPending = 0;
        for (final c in checklists) {
          if (_isChecklistDone(c['status'] as String? ?? '')) {
            checklistComplete++;
          } else {
            checklistPending++;
          }
        }

        // Maintenance open vs resolved
        int maintOpen = 0, maintResolved = 0;
        for (final m in maintenance) {
          if (_isMaintResolved(m['status'] as String? ?? '')) {
            maintResolved++;
          } else {
            maintOpen++;
          }
        }

        final statusColors = <String, Color>{
          'reported': Colors.orange,
          'protest_filed': Colors.red,
          'hearing_scheduled': Colors.purple,
          'hearing_complete': Colors.blue,
          'resolved': Colors.green,
          'withdrawn': Colors.grey,
        };

        return SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top metrics
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _MetricCard('Events', '$eventCount', Icons.event, Colors.blue),
                  _MetricCard('Total Check-Ins', '${checkins.length}',
                      Icons.how_to_reg, Colors.teal),
                  _MetricCard(
                      'Avg Fleet Size', avgFleet, Icons.sailing, Colors.indigo),
                  _MetricCard('Incidents', '${incidents.length}', Icons.report,
                      Colors.orange),
                  _MetricCard('Maintenance', '${maintenance.length}',
                      Icons.build, Colors.brown),
                  _MetricCard('Checklists', '${checklists.length}',
                      Icons.checklist, Colors.green),
                ],
              ),
              const SizedBox(height: 20),

              // Row of charts
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Fleet Size per Event (Engagement)
                  Expanded(
                    flex: 2,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.sailing,
                                    size: 16, color: Colors.blue),
                                const SizedBox(width: 6),
                                Text('Engagement — Fleet Size per Event',
                                    style:
                                        Theme.of(context).textTheme.titleSmall),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 180,
                              child: fleetByEvent.isEmpty
                                  ? const Center(child: Text('No data'))
                                  : BarChart(
                                      BarChartData(
                                        barGroups: fleetByEvent.entries
                                            .toList()
                                            .asMap()
                                            .entries
                                            .map((e) => BarChartGroupData(
                                                  x: e.key,
                                                  barRods: [
                                                    BarChartRodData(
                                                      toY: e.value.value
                                                          .toDouble(),
                                                      color: Colors.blue,
                                                      width: 14,
                                                    ),
                                                  ],
                                                ))
                                            .toList(),
                                        titlesData: const FlTitlesData(
                                          leftTitles: AxisTitles(
                                            sideTitles: SideTitles(
                                              showTitles: true,
                                              reservedSize: 30,
                                            ),
                                          ),
                                          bottomTitles: AxisTitles(
                                            sideTitles:
                                                SideTitles(showTitles: false),
                                          ),
                                          topTitles: AxisTitles(
                                            sideTitles:
                                                SideTitles(showTitles: false),
                                          ),
                                          rightTitles: AxisTitles(
                                            sideTitles:
                                                SideTitles(showTitles: false),
                                          ),
                                        ),
                                        borderData: FlBorderData(show: false),
                                        gridData: const FlGridData(show: true),
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Incident Status Donut (Competition)
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.report,
                                    size: 16, color: Colors.orange),
                                const SizedBox(width: 6),
                                Text('Competition — Incidents',
                                    style:
                                        Theme.of(context).textTheme.titleSmall),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 180,
                              child: incidentByStatus.isEmpty
                                  ? const Center(child: Text('No incidents'))
                                  : PieChart(
                                      PieChartData(
                                        sections: incidentByStatus.entries
                                            .map((e) => PieChartSectionData(
                                                  value: e.value.toDouble(),
                                                  title: '${e.key}\n${e.value}',
                                                  color: statusColors[e.key] ??
                                                      Colors.grey,
                                                  titleStyle: const TextStyle(
                                                    fontSize: 9,
                                                    color: Colors.white,
                                                  ),
                                                  radius: 70,
                                                ))
                                            .toList(),
                                        sectionsSpace: 2,
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),

                  // Operations — Checklists + Maintenance
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.checklist,
                                    size: 16, color: Colors.green),
                                const SizedBox(width: 6),
                                Text('Operations',
                                    style:
                                        Theme.of(context).textTheme.titleSmall),
                              ],
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 180,
                              child: (checklistComplete +
                                          checklistPending +
                                          maintOpen +
                                          maintResolved ==
                                      0)
                                  ? const Center(child: Text('No data'))
                                  : PieChart(
                                      PieChartData(
                                        sections: [
                                          if (checklistComplete > 0)
                                            PieChartSectionData(
                                              value:
                                                  checklistComplete.toDouble(),
                                              title: 'Done\n$checklistComplete',
                                              color: Colors.green,
                                              titleStyle: const TextStyle(
                                                fontSize: 9,
                                                color: Colors.white,
                                              ),
                                              radius: 70,
                                            ),
                                          if (checklistPending > 0)
                                            PieChartSectionData(
                                              value:
                                                  checklistPending.toDouble(),
                                              title:
                                                  'Pending\n$checklistPending',
                                              color: Colors.orange,
                                              titleStyle: const TextStyle(
                                                fontSize: 9,
                                                color: Colors.white,
                                              ),
                                              radius: 70,
                                            ),
                                          if (maintOpen > 0)
                                            PieChartSectionData(
                                              value: maintOpen.toDouble(),
                                              title: 'Maint Open\n$maintOpen',
                                              color: Colors.red.shade300,
                                              titleStyle: const TextStyle(
                                                fontSize: 9,
                                                color: Colors.white,
                                              ),
                                              radius: 70,
                                            ),
                                          if (maintResolved > 0)
                                            PieChartSectionData(
                                              value: maintResolved.toDouble(),
                                              title:
                                                  'Maint Done\n$maintResolved',
                                              color: Colors.teal,
                                              titleStyle: const TextStyle(
                                                fontSize: 9,
                                                color: Colors.white,
                                              ),
                                              radius: 70,
                                            ),
                                        ],
                                        sectionsSpace: 2,
                                      ),
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard(this.label, this.value, this.icon, this.color);
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value,
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.bold)),
                Text(label,
                    style:
                        TextStyle(fontSize: 11, color: Colors.grey.shade600)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════
// Tab 2 — Volunteer Stats
// ═══════════════════════════════════════════════════════

class _VolunteerStatsTab extends StatelessWidget {
  const _VolunteerStatsTab({
    required this.db,
    required this.clubId,
    required this.dateRange,
  });
  final SupabaseClient db;
  final String clubId;
  final DateTimeRange dateRange;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: db
          .from('event_crew_slots')
          .select('member_name')
          .eq('club_id', clubId),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('Failed to load volunteers: ${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snap.data!;
        final countByMember = <String, int>{};
        var assignedTotal = 0;
        for (final row in rows) {
          final name = (row['member_name'] as String?)?.trim();
          if (name == null || name.isEmpty) continue;
          assignedTotal++;
          countByMember[name] = (countByMember[name] ?? 0) + 1;
        }
        final sorted = countByMember.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));

        final avg = sorted.isNotEmpty
            ? sorted.map((e) => e.value).reduce((a, b) => a + b) / sorted.length
            : 0.0;

        return _ReportLayout(
          metrics: [
            _MetricTile('Total Assignments', '$assignedTotal'),
            _MetricTile('Volunteers', '${sorted.length}'),
            _MetricTile('Avg Duties/Volunteer', avg.toStringAsFixed(1)),
          ],
          chart: SizedBox(
            height: 200,
            child: sorted.isEmpty
                ? const Center(child: Text('No data'))
                : BarChart(
                    BarChartData(
                      barGroups: sorted
                          .take(15)
                          .toList()
                          .asMap()
                          .entries
                          .map((e) => BarChartGroupData(
                                x: e.key,
                                barRods: [
                                  BarChartRodData(
                                    toY: e.value.value.toDouble(),
                                    color: Colors.purple,
                                    width: 14,
                                  ),
                                ],
                              ))
                          .toList(),
                      titlesData: const FlTitlesData(
                        leftTitles: AxisTitles(
                          sideTitles:
                              SideTitles(showTitles: true, reservedSize: 30),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        topTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                    ),
                  ),
          ),
          chartTitle: 'Duties per Volunteer (Top 15)',
          table: DataTable(
            columns: const [
              DataColumn(label: Text('Volunteer')),
              DataColumn(label: Text('Duties')),
            ],
            rows: sorted
                .map((e) => DataRow(cells: [
                      DataCell(Text(e.key)),
                      DataCell(Text('${e.value}')),
                    ]))
                .toList(),
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════
// Tab 3 — Maintenance Report
// ═══════════════════════════════════════════════════════

class _MaintenanceReportTab extends StatelessWidget {
  const _MaintenanceReportTab({
    required this.db,
    required this.clubId,
    required this.dateRange,
  });
  final SupabaseClient db;
  final String clubId;
  final DateTimeRange dateRange;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: db
          .from('maintenance_requests')
          .select('status, category')
          .eq('club_id', clubId),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
              child: Text('Failed to load maintenance: ${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snap.data!;
        int open = 0, resolved = 0;
        final byCategory = <String, int>{};
        for (final d in rows) {
          final status = d['status'] as String? ?? '';
          if (_isMaintResolved(status)) {
            resolved++;
          } else {
            open++;
          }
          final cat = d['category'] as String? ?? 'Other';
          byCategory[cat] = (byCategory[cat] ?? 0) + 1;
        }

        return _ReportLayout(
          metrics: [
            _MetricTile('Total Requests', '${rows.length}'),
            _MetricTile('Open', '$open'),
            _MetricTile('Resolved', '$resolved'),
          ],
          chart: SizedBox(
            height: 200,
            child: byCategory.isEmpty
                ? const Center(child: Text('No data'))
                : PieChart(
                    PieChartData(
                      sections: byCategory.entries
                          .toList()
                          .asMap()
                          .entries
                          .map((e) {
                        final colors = [
                          Colors.blue,
                          Colors.red,
                          Colors.green,
                          Colors.orange,
                          Colors.purple,
                          Colors.teal,
                        ];
                        return PieChartSectionData(
                          value: e.value.value.toDouble(),
                          title: '${e.value.key}\n${e.value.value}',
                          color: colors[e.key % colors.length],
                          titleStyle: const TextStyle(
                              fontSize: 10, color: Colors.white),
                          radius: 80,
                        );
                      }).toList(),
                      sectionsSpace: 2,
                    ),
                  ),
          ),
          chartTitle: 'Requests by Category',
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════
// Tab 4 — Fleet Participation
// ═══════════════════════════════════════════════════════

class _FleetParticipationTab extends StatelessWidget {
  const _FleetParticipationTab({
    required this.db,
    required this.clubId,
    required this.dateRange,
  });
  final SupabaseClient db;
  final String clubId;
  final DateTimeRange dateRange;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: db
          .from('boats')
          .select('boat_name, sail_number, race_count')
          .eq('club_id', clubId)
          .eq('is_active', true),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('Failed to load fleet: ${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snap.data!;
        final boats = rows
            .map((data) => {
                  'name':
                      '${data['boat_name'] ?? ''} (${data['sail_number'] ?? ''})',
                  'count': (data['race_count'] as num?)?.toInt() ?? 0,
                })
            .toList()
          ..sort(
            (a, b) => (b['count'] as int).compareTo(a['count'] as int),
          );

        return _ReportLayout(
          metrics: [
            _MetricTile('Active Boats', '${rows.length}'),
            _MetricTile(
              'Avg Races',
              rows.isNotEmpty
                  ? (boats.map((b) => b['count'] as int).reduce((a, b) => a + b) /
                          rows.length)
                      .toStringAsFixed(1)
                  : '0',
            ),
          ],
          chart: SizedBox(
            height: 200,
            child: boats.isEmpty
                ? const Center(child: Text('No data'))
                : BarChart(
                    BarChartData(
                      barGroups: boats
                          .take(20)
                          .toList()
                          .asMap()
                          .entries
                          .map((e) => BarChartGroupData(
                                x: e.key,
                                barRods: [
                                  BarChartRodData(
                                    toY: (e.value['count'] as int).toDouble(),
                                    color: Colors.teal,
                                    width: 12,
                                  ),
                                ],
                              ))
                          .toList(),
                      titlesData: const FlTitlesData(
                        leftTitles: AxisTitles(
                          sideTitles:
                              SideTitles(showTitles: true, reservedSize: 30),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        topTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                    ),
                  ),
          ),
          chartTitle: 'Races per Boat (Top 20)',
          table: DataTable(
            columns: const [
              DataColumn(label: Text('Boat')),
              DataColumn(label: Text('Races')),
            ],
            rows: boats
                .map((b) => DataRow(cells: [
                      DataCell(Text(b['name'] as String)),
                      DataCell(Text('${b['count']}')),
                    ]))
                .toList(),
          ),
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════
// Tab 5 — Conditions Analysis
// ═══════════════════════════════════════════════════════

class _ConditionsAnalysisTab extends StatelessWidget {
  const _ConditionsAnalysisTab({
    required this.db,
    required this.clubId,
    required this.dateRange,
  });
  final SupabaseClient db;
  final String clubId;
  final DateTimeRange dateRange;

  @override
  Widget build(BuildContext context) {
    final startDate = _dateOnly(dateRange.start);
    final endDate = _dateOnly(dateRange.end);
    final startIso = _startIso(dateRange.start);
    final endIso = _endIso(dateRange.end);

    return FutureBuilder<List<List<Map<String, dynamic>>>>(
      future: Future.wait([
        db
            .from('race_events')
            .select('id, name, event_date')
            .eq('club_id', clubId)
            .gte('event_date', startDate)
            .lte('event_date', endDate)
            .order('event_date'),
        db
            .from('boat_checkins')
            .select('event_id')
            .eq('club_id', clubId)
            .gte('checked_in_at', startIso)
            .lte('checked_in_at', endIso),
        db
            .from('weather_entries')
            .select('event_id, wind_speed_kts')
            .eq('club_id', clubId)
            .gte('observed_at', startIso)
            .lte('observed_at', endIso),
      ]),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
              child: Text('Failed to load conditions: ${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final events = snap.data![0];
        final checkins = snap.data![1];
        final weather = snap.data![2];

        // Build fleet size per event
        final fleetByEvent = <String, int>{};
        for (final c in checkins) {
          final eid = c['event_id'] as String? ?? '';
          fleetByEvent[eid] = (fleetByEvent[eid] ?? 0) + 1;
        }
        final windByEvent = _averageWindByEvent(weather);

        // Build event data with weather logs
        final eventRows = <_ConditionRow>[];
        for (final d in events) {
          final eid = d['id'] as String? ?? '';
          final wind = windByEvent[eid];
          final fleet = fleetByEvent[eid] ?? 0;
          final name = d['name'] as String? ?? '';
          final date = _parseDate(d['event_date']);
          eventRows.add(_ConditionRow(
            name: name,
            date: date,
            windKts: wind,
            fleetSize: fleet,
          ));
        }

        // Scatter data: wind vs fleet size
        final scatterSpots = eventRows
            .where((r) => r.windKts != null && r.fleetSize > 0)
            .map((r) => FlSpot(r.windKts!, r.fleetSize.toDouble()))
            .toList();

        final avgFleet = eventRows.isNotEmpty
            ? eventRows.map((r) => r.fleetSize).reduce((a, b) => a + b) /
                eventRows.length
            : 0.0;
        final withWind = eventRows.where((r) => r.windKts != null).toList();
        final avgWind = withWind.isNotEmpty
            ? withWind.map((r) => r.windKts!).reduce((a, b) => a + b) /
                withWind.length
            : 0.0;
        final maxWind = withWind.isNotEmpty
            ? withWind.map((r) => r.windKts!).reduce((a, b) => a > b ? a : b)
            : 0.0;

        return _ReportLayout(
          metrics: [
            _MetricTile('Race Days', '${events.length}'),
            _MetricTile('Avg Fleet', avgFleet.toStringAsFixed(1)),
            _MetricTile('Avg Wind', '${avgWind.toStringAsFixed(1)} kts'),
            _MetricTile('Max Wind', '${maxWind.toStringAsFixed(0)} kts'),
          ],
          chart: SizedBox(
            height: 250,
            child: scatterSpots.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.air, size: 40, color: Colors.grey.shade300),
                        const SizedBox(height: 8),
                        const Text(
                          'No wind data recorded yet.\n'
                          'Weather entries logged on race events appear here.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                      ],
                    ),
                  )
                : ScatterChart(
                    ScatterChartData(
                      scatterSpots: scatterSpots
                          .map((s) => ScatterSpot(
                                s.x,
                                s.y,
                                dotPainter: FlDotCirclePainter(
                                  radius: 6,
                                  color: Colors.blue.withValues(alpha: 0.7),
                                  strokeColor: Colors.blue,
                                  strokeWidth: 1,
                                ),
                              ))
                          .toList(),
                      titlesData: const FlTitlesData(
                        leftTitles: AxisTitles(
                          axisNameWidget: Text('Fleet Size',
                              style: TextStyle(fontSize: 10)),
                          sideTitles:
                              SideTitles(showTitles: true, reservedSize: 30),
                        ),
                        bottomTitles: AxisTitles(
                          axisNameWidget: Text('Wind Speed (kts)',
                              style: TextStyle(fontSize: 10)),
                          sideTitles:
                              SideTitles(showTitles: true, reservedSize: 30),
                        ),
                        topTitles: AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        rightTitles: AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                      ),
                      borderData: FlBorderData(show: true),
                      gridData: const FlGridData(show: true),
                    ),
                  ),
          ),
          chartTitle:
              'Wind Speed vs Fleet Size — Do high-wind days reduce turnout?',
          table: DataTable(
            columns: const [
              DataColumn(label: Text('Event')),
              DataColumn(label: Text('Date')),
              DataColumn(label: Text('Wind (kts)')),
              DataColumn(label: Text('Fleet Size')),
            ],
            rows: eventRows
                .map((r) => DataRow(cells: [
                      DataCell(Text(r.name)),
                      DataCell(Text(r.date != null
                          ? DateFormat.yMMMd().format(r.date!)
                          : '—')),
                      DataCell(Text(r.windKts?.toStringAsFixed(1) ?? '—')),
                      DataCell(Text('${r.fleetSize}')),
                    ]))
                .toList(),
          ),
        );
      },
    );
  }
}

class _ConditionRow {
  const _ConditionRow({
    required this.name,
    this.date,
    this.windKts,
    required this.fleetSize,
  });
  final String name;
  final DateTime? date;
  final double? windKts;
  final int fleetSize;
}

// ═══════════════════════════════════════════════════════
// Tab 6 — Checklist Compliance
// ═══════════════════════════════════════════════════════

class _ChecklistComplianceTab extends StatelessWidget {
  const _ChecklistComplianceTab({
    required this.db,
    required this.clubId,
    required this.dateRange,
  });
  final SupabaseClient db;
  final String clubId;
  final DateTimeRange dateRange;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: db
          .from('checklist_completions')
          .select('status')
          .eq('club_id', clubId),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
              child: Text('Failed to load checklists: ${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snap.data!;
        int completed = 0, partial = 0;
        for (final d in rows) {
          final status = d['status'] as String? ?? '';
          if (_isChecklistDone(status)) {
            completed++;
          } else {
            partial++;
          }
        }
        final rate = rows.isNotEmpty
            ? (completed / rows.length * 100).toStringAsFixed(0)
            : '0';

        return _ReportLayout(
          metrics: [
            _MetricTile('Total', '${rows.length}'),
            _MetricTile('Completed', '$completed'),
            _MetricTile('Partial', '$partial'),
            _MetricTile('Completion Rate', '$rate%'),
          ],
          chart: SizedBox(
            height: 200,
            child: rows.isEmpty
                ? const Center(child: Text('No data'))
                : PieChart(
                    PieChartData(
                      sections: [
                        if (completed > 0)
                          PieChartSectionData(
                            value: completed.toDouble(),
                            title: 'Done\n$completed',
                            color: Colors.green,
                            radius: 80,
                            titleStyle: const TextStyle(
                                fontSize: 11, color: Colors.white),
                          ),
                        if (partial > 0)
                          PieChartSectionData(
                            value: partial.toDouble(),
                            title: 'Partial\n$partial',
                            color: Colors.orange,
                            radius: 80,
                            titleStyle: const TextStyle(
                                fontSize: 11, color: Colors.white),
                          ),
                      ],
                      sectionsSpace: 2,
                    ),
                  ),
          ),
          chartTitle: 'Completion Status',
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════
// Tab 7 — Incident Summary
// ═══════════════════════════════════════════════════════

class _IncidentSummaryTab extends StatelessWidget {
  const _IncidentSummaryTab({
    required this.db,
    required this.clubId,
    required this.dateRange,
  });
  final SupabaseClient db;
  final String clubId;
  final DateTimeRange dateRange;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: db
          .from('incidents')
          .select(
            'id, description, status, reported_by_name, rules_alleged, incident_boats(sail_number, boat_name)',
          )
          .eq('club_id', clubId),
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
              child: Text('Failed to load incidents: ${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final rows = snap.data!;
        int protests = 0, resolved = 0;
        final rulesCited = <String, int>{};
        final rowsByRule = <String, List<Map<String, dynamic>>>{};

        for (final d in rows) {
          final status = d['status'] as String? ?? '';
          if (status == 'protest_filed' ||
              status == 'hearing_scheduled' ||
              status == 'hearing_complete') {
            protests++;
          }
          if (status == 'resolved') {
            resolved++;
          }

          final rules = List<String>.from(d['rules_alleged'] as List? ?? []);
          for (final r in rules) {
            final ruleNum = r.split(' – ').first;
            rulesCited[ruleNum] = (rulesCited[ruleNum] ?? 0) + 1;
            rowsByRule.putIfAbsent(ruleNum, () => []).add(d);
          }
        }

        final sortedRules = rulesCited.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        final top10 = sortedRules.take(10).toList();

        return _ReportLayout(
          metrics: [
            _MetricTile('Total Incidents', '${rows.length}'),
            _MetricTile('Protests Filed', '$protests'),
            _MetricTile('Resolved', '$resolved'),
          ],
          chart: SizedBox(
            height: 200,
            child: sortedRules.isEmpty
                ? const Center(child: Text('No rules cited'))
                : BarChart(
                    BarChartData(
                      barTouchData: BarTouchData(
                        touchCallback: (event, response) {
                          if (event.isInterestedForInteractions &&
                              response?.spot != null) {
                            final idx = response!.spot!.touchedBarGroupIndex;
                            if (idx >= 0 && idx < top10.length) {
                              final rule = top10[idx].key;
                              final matching = rowsByRule[rule] ?? [];
                              _showDrillDown(context, 'Rule $rule', matching);
                            }
                          }
                        },
                      ),
                      barGroups: top10
                          .asMap()
                          .entries
                          .map((e) => BarChartGroupData(
                                x: e.key,
                                barRods: [
                                  BarChartRodData(
                                    toY: e.value.value.toDouble(),
                                    color: Colors.red,
                                    width: 16,
                                  ),
                                ],
                              ))
                          .toList(),
                      titlesData: FlTitlesData(
                        leftTitles: const AxisTitles(
                          sideTitles:
                              SideTitles(showTitles: true, reservedSize: 30),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 30,
                            getTitlesWidget: (value, meta) {
                              final i = value.toInt();
                              if (i < 0 || i >= top10.length) {
                                return const SizedBox.shrink();
                              }
                              return Text(top10[i].key,
                                  style: const TextStyle(fontSize: 9));
                            },
                          ),
                        ),
                        topTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                        rightTitles: const AxisTitles(
                            sideTitles: SideTitles(showTitles: false)),
                      ),
                      borderData: FlBorderData(show: false),
                    ),
                  ),
          ),
          chartTitle: 'Most Cited Rules (tap bar for details)',
          table: DataTable(
            columns: const [
              DataColumn(label: Text('Rule')),
              DataColumn(label: Text('Times Cited')),
            ],
            rows: sortedRules
                .map((e) => DataRow(
                      cells: [
                        DataCell(Text(e.key)),
                        DataCell(Text('${e.value}')),
                      ],
                      onSelectChanged: (_) {
                        final matching = rowsByRule[e.key] ?? [];
                        _showDrillDown(context, 'Rule ${e.key}', matching);
                      },
                    ))
                .toList(),
          ),
        );
      },
    );
  }

  static void _showDrillDown(
    BuildContext context,
    String title,
    List<Map<String, dynamic>> docs,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
            '$title — ${docs.length} incident${docs.length == 1 ? '' : 's'}'),
        content: SizedBox(
          width: 500,
          height: 400,
          child: docs.isEmpty
              ? const Center(child: Text('No matching incidents'))
              : ListView.builder(
                  itemCount: docs.length,
                  itemBuilder: (_, i) {
                    final d = docs[i];
                    final desc = d['description'] as String? ?? '';
                    final status = d['status'] as String? ?? '';
                    final reporter = d['reported_by_name'] as String? ?? '';
                    final boats = (d['incident_boats'] as List?)
                            ?.map((b) =>
                                '${(b as Map)['sail_number'] ?? ''} ${b['boat_name'] ?? ''}')
                            .join(', ') ??
                        '';
                    return Card(
                      child: ListTile(
                        title: Text(desc,
                            maxLines: 2, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          'Status: $status · Reporter: $reporter\nBoats: $boats',
                          style: const TextStyle(fontSize: 11),
                        ),
                        isThreeLine: true,
                      ),
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════
// Shared report layout
// ═══════════════════════════════════════════════════════

class _ReportLayout extends StatelessWidget {
  const _ReportLayout({
    required this.metrics,
    required this.chart,
    required this.chartTitle,
    this.table,
  });

  final List<_MetricTile> metrics;
  final Widget chart;
  final String chartTitle;
  final Widget? table;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Metrics row
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: metrics
                .map((m) => Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            Text(m.value,
                                style: const TextStyle(
                                    fontSize: 28, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 4),
                            Text(m.label,
                                style: TextStyle(
                                    fontSize: 12, color: Colors.grey.shade600)),
                          ],
                        ),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 16),

          // Chart
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(chartTitle,
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 12),
                  chart,
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Table
          if (table != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: table!,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MetricTile {
  const _MetricTile(this.label, this.value);
  final String label;
  final String value;
}
