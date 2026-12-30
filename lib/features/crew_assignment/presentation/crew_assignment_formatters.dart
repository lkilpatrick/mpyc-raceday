import 'package:flutter/material.dart';

import '../domain/crew_assignment_repository.dart';

List<String> calendarSeries(Iterable<RaceEvent> events) => {
  for (final e in events)
    if (e.seriesName.isNotEmpty) e.seriesName,
}.toList()..sort();

/// Between seasons open on the next event instead of an empty month.
/// Keep the current month visible when it contains any club listings.
DateTime calendarMonth(Iterable<RaceEvent> events, DateTime today) {
  final current = DateTime(today.year, today.month);
  DateTime? next;
  for (final event in events) {
    if (DateUtils.isSameMonth(event.date, current)) return current;
    if (event.date.isAfter(current) &&
        (next == null || event.date.isBefore(next))) {
      next = event.date;
    }
  }
  return next == null ? current : DateTime(next.year, next.month);
}

String roleLabel(CrewRole role) {
  switch (role) {
    case CrewRole.pro:
      return 'PRO';
    case CrewRole.signalBoat:
      return 'Signal Boat';
    case CrewRole.markBoat:
      return 'Mark Boat';
    case CrewRole.safetyBoat:
      return 'Safety';
  }
}

String statusLabel(ConfirmationStatus status) {
  switch (status) {
    case ConfirmationStatus.pending:
      return 'Pending';
    case ConfirmationStatus.confirmed:
      return 'Confirmed';
    case ConfirmationStatus.declined:
      return 'Declined';
  }
}

Color statusColor(ConfirmationStatus status) {
  switch (status) {
    case ConfirmationStatus.pending:
      return Colors.orange;
    case ConfirmationStatus.confirmed:
      return Colors.green;
    case ConfirmationStatus.declined:
      return Colors.red;
  }
}

String eventStatusLabel(EventStatus status) {
  switch (status) {
    case EventStatus.scheduled:
      return 'Scheduled';
    case EventStatus.cancelled:
      return 'Cancelled';
    case EventStatus.completed:
      return 'Completed';
  }
}

/// True when the event's date is before today (local time).
bool isPastEvent(RaceEvent event, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final startOfToday = DateTime(n.year, n.month, n.day);
  return event.date.isBefore(startOfToday);
}

/// Status label that doesn't call a past, never-closed event "Scheduled".
String eventDisplayStatus(RaceEvent event, {DateTime? now}) {
  if (event.status == EventStatus.scheduled && isPastEvent(event, now: now)) {
    return 'Past (not closed)';
  }
  return eventStatusLabel(event.status);
}

/// Export the same totals as the matrix. Treat roster names as plain text
/// even when a spreadsheet would interpret the first character as a formula.
String rotationReportCsv(Map<String, int> duties) {
  final rows = ['member,duties'];
  for (final name in duties.keys.toList()..sort()) {
    final escaped = name.replaceAll('"', '""');
    final safe = RegExp(r'^\s*[=+@-]').hasMatch(name) ? "'$escaped" : escaped;
    rows.add('"$safe",${duties[name]}');
  }
  return rows.join('\r\n');
}
