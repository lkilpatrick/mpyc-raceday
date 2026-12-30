import 'package:flutter/material.dart';

import '../domain/crew_assignment_repository.dart';

/// Outcome of parsing one row of the club's season calendar CSV.
sealed class CsvRow {
  const CsvRow();
}

class CsvSkip extends CsvRow {
  const CsvSkip();
}

class CsvError extends CsvRow {
  const CsvError(this.message);
  final String message;
}

class CsvEvent extends CsvRow {
  const CsvEvent(this.event, {this.clearStartTime = false});
  final RaceEvent event;
  // An explicit TBD supersedes a scheduled time. A skipped column does not.
  final bool clearStartTime;
}

/// Reads and writes the MPYC season calendar CSV format.
abstract final class CrewCalendarCsv {
  /// Parses raw RFC-4180 CSV text into headers and row maps.
  ///
  /// Handles UTF-8 BOM, `\r\n` line endings, quoted fields containing commas
  /// or newlines, escaped `""` quotes, and skips leading metadata/revision
  /// banner rows (such as `Revision 02/04/2026,,,,,,,,`) before the header row.
  static ({List<String> headers, List<Map<String, String>> rows}) parseCsvText(
    String text,
  ) {
    final clean = text.startsWith('\uFEFF') ? text.substring(1) : text;
    final rawRows = _splitCsvRecords(
      clean,
    ).where((r) => r.any((c) => c.trim().isNotEmpty)).toList();
    if (rawRows.isEmpty) {
      return (headers: const <String>[], rows: const <Map<String, String>>[]);
    }

    var headerIdx = 0;
    while (headerIdx + 1 < rawRows.length) {
      final candidate = rawRows[headerIdx];
      final nonEmpty = candidate.where((c) => c.trim().isNotEmpty).toList();
      final isBanner =
          nonEmpty.length == 1 ||
          (nonEmpty.isNotEmpty &&
              nonEmpty.first.trim().toLowerCase().startsWith('revision'));
      if (!isBanner) break;
      headerIdx++;
    }

    final rawHeaders = rawRows[headerIdx].map((h) => h.trim()).toList();
    final headers = <String>[];
    final seen = <String, int>{};
    for (var i = 0; i < rawHeaders.length; i++) {
      final base = rawHeaders[i].isEmpty ? 'Column ${i + 1}' : rawHeaders[i];
      final count = (seen[base] ?? 0) + 1;
      seen[base] = count;
      headers.add(count == 1 ? base : '$base ($count)');
    }

    final rows = <Map<String, String>>[];
    for (final parts in rawRows.skip(headerIdx + 1)) {
      final row = <String, String>{};
      for (var i = 0; i < headers.length; i++) {
        row[headers[i]] = i < parts.length ? parts[i].trim() : '';
      }
      rows.add(row);
    }

    return (headers: headers, rows: rows);
  }

  static List<List<String>> _splitCsvRecords(String input) {
    final records = <List<String>>[];
    var row = <String>[];
    final field = StringBuffer();
    var inQuotes = false;

    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      if (inQuotes) {
        if (ch == '"') {
          if (i + 1 < input.length && input[i + 1] == '"') {
            field.write('"');
            i++;
          } else {
            inQuotes = false;
          }
        } else {
          field.write(ch);
        }
      } else {
        if (ch == '"') {
          inQuotes = true;
        } else if (ch == ',') {
          row.add(field.toString());
          field.clear();
        } else if (ch == '\r') {
          row.add(field.toString());
          field.clear();
          records.add(row);
          row = <String>[];
          if (i + 1 < input.length && input[i + 1] == '\n') i++;
        } else if (ch == '\n') {
          row.add(field.toString());
          field.clear();
          records.add(row);
          row = <String>[];
        } else {
          field.write(ch);
        }
      }
    }

    if (field.isNotEmpty || row.isNotEmpty) {
      row.add(field.toString());
      records.add(row);
    }
    return records;
  }

  // Some weekend events list two days in a single Start Date cell.
  static final _pairedDate = RegExp(
    r'^(?:[a-z]+\s*/\s*[a-z]+,\s*)?([a-z]+)\s+(\d{1,2})\s*&\s*(\d{1,2}),\s*(\d{4})$',
    caseSensitive: false,
  );

  /// Expand dates the same way for the preview and the actual import.
  /// Reject a bad pair as a unit to avoid a partial weekend.
  static Iterable<CsvRow> parseRows(Iterable<Map<String, String>> rows) sync* {
    for (final row in rows) {
      final raw = (row['Start Date'] ?? row['Date'] ?? '').trim();
      final pair = _pairedDate.firstMatch(raw);
      if (pair == null) {
        yield parseRow(row);
        continue;
      }
      final first = parseDate('${pair[1]} ${pair[2]}, ${pair[4]}');
      final second = parseDate('${pair[1]} ${pair[3]}, ${pair[4]}');
      if (first == null || second == null || !second.isAfter(first)) {
        yield CsvError('Invalid dates: $raw');
        continue;
      }
      for (final day in [first, second]) {
        yield parseRow({...row, 'Start Date': formatDate(day)});
      }
    }
  }

  /// Parses one mapped, single-day row. New events have no id or crew.
  static CsvRow parseRow(Map<String, String> row) {
    final name = (row['Title'] ?? row['Event Name'] ?? '').trim();
    final dateRaw = (row['Start Date'] ?? row['Date'] ?? '').trim();
    final timeRaw = (row['Start Time'] ?? '').trim();
    final description = (row['Description'] ?? '').trim();
    // Month headers, blank rows and the revision header are skipped.
    if (name.isEmpty || dateRaw.isEmpty) return const CsvSkip();
    if (name.toLowerCase().startsWith('revision')) return const CsvSkip();
    final date = parseDate(dateRaw);
    if (date == null) return CsvError('Invalid date for "$name": $dateRaw');
    final clearTime = const {
      'TBD',
      'NA',
      'N/A',
      '?',
    }.contains(timeRaw.toUpperCase());
    final start = parseTime(timeRaw);
    if (timeRaw.isNotEmpty && !clearTime && start == null) {
      return CsvError('Invalid time for "$name": $timeRaw');
    }
    final seriesName = deriveSeries(name, description);
    return CsvEvent(
      RaceEvent(
        id: '',
        name: name,
        date: date,
        seriesId: seriesName.toLowerCase().replaceAll(' ', '_'),
        seriesName: seriesName,
        status: EventStatus.scheduled,
        startTime: start,
        description: description,
        location: (row['Location'] ?? '').trim(),
        contact: (row['Contact'] ?? '').trim(),
        extraInfo: (row['Extra Info'] ?? '').trim(),
        rcFleet: (row['RC Fleet'] ?? '').trim(),
        raceCommittee: (row['Race Committee'] ?? '').trim(),
      ),
      clearStartTime: clearTime,
    );
  }

  static Map<String, String> toRow(RaceEvent event) => {
    'Title': event.name,
    'Start Date': formatDate(event.date),
    'Start Time': event.startTime != null ? formatTime(event.startTime!) : '',
    'Description': event.description,
    'Location': event.location,
    'Contact': event.contact,
    'Extra Info': event.extraInfo,
    'RC Fleet': event.rcFleet,
    'Race Committee': event.raceCommittee,
  };

  /// Parse a time string like "1:00 PM", "6:00 PM", "TBD", "?" into a TimeOfDay.
  static TimeOfDay? parseTime(String? raw) {
    if (raw == null) return null;
    final s = raw.trim();
    if (s.isEmpty || s == 'TBD' || s == '?') return null;

    // Accept the club's 12-hour time or a 24-hour time from a CSV export.
    final match = RegExp(
      r'^(\d{1,2}):([0-5]\d)\s*(AM|PM)?$',
      caseSensitive: false,
    ).firstMatch(s);
    if (match != null) {
      var hour = int.parse(match.group(1)!);
      final minute = int.parse(match.group(2)!);
      final amPm = match.group(3)?.toUpperCase();
      if (amPm == null ? hour > 23 : hour < 1 || hour > 12) return null;
      if (amPm == 'PM' && hour != 12) hour += 12;
      if (amPm == 'AM' && hour == 12) hour = 0;
      return TimeOfDay(hour: hour, minute: minute);
    }
    return null;
  }

  /// Parse date strings like "Sunday, February 08, 2026" or "Saturday, June 6,2026"
  static DateTime? parseDate(String? raw) {
    if (raw == null) return null;
    var s = raw.trim();
    if (s.isEmpty) return null;

    // Only strip a weekday prefix. "June 5,2027" has no weekday.
    s = s.replaceFirst(RegExp(r'^[a-zA-Z]+,\s*'), '');

    // Try "Month DD, YYYY"
    final months = {
      'january': 1,
      'february': 2,
      'march': 3,
      'april': 4,
      'may': 5,
      'june': 6,
      'july': 7,
      'august': 8,
      'september': 9,
      'october': 10,
      'november': 11,
      'december': 12,
    };

    final match = RegExp(r'^(\w+)\s+(\d{1,2}),?\s*(\d{4})$').firstMatch(s);
    if (match != null) {
      final month = months[match.group(1)!.toLowerCase()];
      final day = int.tryParse(match.group(2)!);
      final year = int.tryParse(match.group(3)!);
      if (month != null && day != null && year != null) {
        final date = DateTime(year, month, day);
        return date.month == month && date.day == day ? date : null;
      }
    }

    // DateTime.tryParse alone rolls impossible dates into the next month.
    final iso = RegExp(r'^(\d{4})-?(\d\d)-?(\d\d)$').firstMatch(s);
    if (iso == null) return null;
    final date = DateTime.tryParse(s);
    return date != null &&
            date.month == int.parse(iso[2]!) &&
            date.day == int.parse(iso[3]!)
        ? date
        : null;
  }

  /// Derive a series name from the event title.
  static String deriveSeries(String name, String description) {
    final lower = name.toLowerCase();
    if (lower.contains('sunset series')) return 'Sunset Series';
    if (lower.contains('chowder')) return 'Chowder Cup';
    if (lower.contains('phrf spring')) return 'PHRF Spring';
    if (lower.contains('phrf fall')) return 'PHRF Fall';
    if (lower.contains('one design spring')) return 'One Design Spring';
    if (lower.contains('one design summer')) return 'One Design Summer';
    if (lower.contains('one design fall')) return 'One Design Fall';
    if (lower.contains('mbyra')) return 'MBYRA';
    if (lower.contains('commodore')) return 'Commodores Regatta';
    if (lower.contains('national')) return 'Nationals';
    if (lower.contains('youth') || lower.contains('junior')) return 'Youth';
    if (lower.contains('clinic') || lower.contains('training')) {
      return 'Training';
    }
    return 'Special Events';
  }

  static String formatDate(DateTime d) {
    const days = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const months = [
      '',
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    final dayName = days[d.weekday - 1];
    final monthName = months[d.month];
    final dayNum = d.day.toString().padLeft(2, '0');
    return '$dayName, $monthName $dayNum, ${d.year}';
  }

  static String formatTime(TimeOfDay t) {
    final hour = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final minute = t.minute.toString().padLeft(2, '0');
    final amPm = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$minute $amPm';
  }
}
