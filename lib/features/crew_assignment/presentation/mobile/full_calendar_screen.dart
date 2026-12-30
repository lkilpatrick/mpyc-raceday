import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/clock.dart';
import '../../domain/crew_assignment_repository.dart';
import '../crew_assignment_formatters.dart';
import '../crew_assignment_providers.dart';

class FullCalendarScreen extends ConsumerStatefulWidget {
  const FullCalendarScreen({super.key});

  @override
  ConsumerState<FullCalendarScreen> createState() => _FullCalendarScreenState();
}

class _FullCalendarScreenState extends ConsumerState<FullCalendarScreen> {
  DateTime? _focused;
  String _series = '';

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Season Calendar')),
    body: SafeArea(child: _calendar(context)),
  );

  Widget _calendar(BuildContext context) {
    final eventsAsync = ref.watch(upcomingEventsProvider);
    final today = ref.watch(clockProvider)();
    final colors = Theme.of(context).colorScheme;
    return eventsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
      data: (events) {
        final names = calendarSeries(events);
        final series = names.contains(_series) ? _series : '';
        final filtered = events.where(
          (event) => series.isEmpty || event.seriesName == series,
        );
        final month = _focused ?? calendarMonth(filtered, today);
        final offset = month.weekday % 7;
        final days = DateUtils.getDaysInMonth(month.year, month.month);
        final byDay = <int, List<RaceEvent>>{};
        for (final event in filtered) {
          if (DateUtils.isSameMonth(event.date, month)) {
            (byDay[event.date.day] ??= []).add(event);
          }
        }
        void move(int delta) => setState(() {
          _focused = DateUtils.addMonthsToMonthDate(month, delta);
        });

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: DropdownButton<String>(
                isExpanded: true,
                value: series,
                items: [
                  const DropdownMenuItem(value: '', child: Text('All series')),
                  for (final name in names)
                    DropdownMenuItem(value: name, child: Text(name)),
                ],
                onChanged: (value) => setState(() {
                  _series = value ?? '';
                  _focused = null;
                }),
              ),
            ),
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous month',
                  onPressed: () => move(-1),
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    DateFormat.yMMMM().format(month),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Next month',
                  onPressed: () => move(1),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            Row(
              children: [
                for (final label in MaterialLocalizations.of(
                  context,
                ).narrowWeekdays)
                  Expanded(child: Center(child: Text(label))),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: GridView.builder(
                itemCount: offset + days,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisExtent: 54,
                ),
                itemBuilder: (context, index) {
                  if (index < offset) return const SizedBox.shrink();
                  // Construct each calendar date directly across DST changes.
                  final day = DateTime(
                    month.year,
                    month.month,
                    index - offset + 1,
                  );
                  final entries = byDay[day.day] ?? const <RaceEvent>[];
                  final isToday = DateUtils.isSameDay(today, day);
                  final count = entries.length;
                  return Semantics(
                    label:
                        '${DateFormat.yMMMMEEEEd().format(day)}, $count ${count == 1 ? "event" : "events"}',
                    excludeSemantics: true,
                    button: true,
                    onTap: () => _showDayEvents(context, day, entries),
                    child: Card(
                      margin: const EdgeInsets.all(2),
                      clipBehavior: Clip.antiAlias,
                      color: isToday ? colors.primaryContainer : null,
                      child: InkWell(
                        onTap: () => _showDayEvents(context, day, entries),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(
                              child: FittedBox(child: Text('${day.day}')),
                            ),
                            const SizedBox(height: 3),
                            SizedBox(
                              height: 6,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  for (final _ in entries.take(3))
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 1,
                                      ),
                                      child: Icon(
                                        Icons.circle,
                                        size: 6,
                                        color: colors.primary,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  void _showDayEvents(
    BuildContext context,
    DateTime day,
    List<RaceEvent> events,
  ) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text(
              DateFormat.yMMMMEEEEd().format(day),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            for (final event in events)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(event.name),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(sheetContext);
                  context.push('/schedule/event/${event.id}');
                },
                subtitle: Text(
                  [
                    if (event.status == EventStatus.cancelled) 'Cancelled',
                    event.startTime?.format(context) ?? 'Time not listed',
                    if (event.location.isNotEmpty && event.location != 'NA')
                      event.location,
                    if (event.seriesName.isNotEmpty) event.seriesName,
                  ].join(' · '),
                ),
              ),
            if (events.isEmpty) const Text('No events'),
          ],
        ),
      ),
    );
  }
}
