import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/services/audit_service.dart';
import '../../data/crew_calendar_csv.dart';
import '../../domain/crew_assignment_repository.dart';
import '../crew_assignment_providers.dart';

class CalendarImportDialog extends ConsumerStatefulWidget {
  const CalendarImportDialog({
    super.key,
    this.initialCsvText,
    this.auditService,
  });

  /// Optional CSV text to pre-load (used in tests or quick imports).
  final String? initialCsvText;
  final AuditService? auditService;

  @override
  ConsumerState<CalendarImportDialog> createState() =>
      _CalendarImportDialogState();
}

class _CalendarImportDialogState extends ConsumerState<CalendarImportDialog> {
  static const _targetColumns = <(String, List<String>)>[
    ('Title', ['title', 'event name', 'event', 'name']),
    ('Start Date', ['start date', 'date']),
    ('Start Time', ['start time', 'time']),
    ('Description', ['description', 'series', 'class', 'classes']),
    ('Location', ['location', 'venue']),
    ('Contact', ['contact', 'pro']),
    ('Extra Info', ['extra info', 'notes', 'boats']),
    ('RC Fleet', ['rc fleet', 'fleet']),
    ('Race Committee', ['race committee', 'rc']),
  ];

  int _step = 0;
  List<Map<String, String>> _rows = [];
  final Map<String, String?> _mapping = {
    for (final col in _targetColumns) col.$1: null,
  };
  List<String> _headers = [];
  String? _fileName;
  String? _parseError;
  List<String> _validationErrors = [];
  int _validRowCount = 0;
  int _skippedRowCount = 0;
  bool _importing = false;
  String? _importError;
  CalendarImportResult? _result;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialCsvText;
    if (initial != null) {
      _loadCsvText(initial, fileName: 'calendar.csv');
    }
  }

  @override
  Widget build(BuildContext context) {
    final canAdvance = switch (_step) {
      0 => _rows.isNotEmpty && _parseError == null,
      1 => _mapping['Title'] != null && _mapping['Start Date'] != null,
      2 => _validRowCount > 0 && _validationErrors.isEmpty,
      3 => !_importing && _result == null,
      _ => false,
    };

    return Dialog(
      child: SizedBox(
        width: 860,
        height: 640,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Import Calendar',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Stepper(
                  currentStep: _step,
                  controlsBuilder: (_, _) => const SizedBox.shrink(),
                  steps: [
                    Step(
                      title: const Text('Upload CSV'),
                      content: _buildUploadStep(),
                    ),
                    Step(
                      title: const Text('Column Mapping'),
                      content: _buildMappingStep(),
                    ),
                    Step(
                      title: const Text('Validation Preview'),
                      content: _buildValidationStep(),
                    ),
                    Step(
                      title: const Text('Confirm & Import'),
                      content: _buildConfirmStep(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: _importing ? null : () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                  const SizedBox(width: 8),
                  if (_step > 0 && _result == null)
                    OutlinedButton(
                      onPressed: _importing
                          ? null
                          : () => setState(() => _step--),
                      child: const Text('Back'),
                    ),
                  const SizedBox(width: 8),
                  if (_result == null)
                    FilledButton(
                      onPressed: canAdvance ? _next : null,
                      child: _importing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(_step == 3 ? 'Run Import' : 'Next'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUploadStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            FilledButton.icon(
              onPressed: _pickFile,
              icon: const Icon(Icons.attach_file),
              label: const Text('Choose .csv file'),
            ),
            if (_fileName != null) ...[
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _fileName!,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 8),
        if (_parseError != null)
          Text(_parseError!, style: const TextStyle(color: Colors.red))
        else
          Text('Parsed rows: ${_rows.length}'),
        const SizedBox(height: 8),
        if (_rows.isNotEmpty)
          SizedBox(
            height: 140,
            child: ListView(
              children: _rows
                  .take(5)
                  .map(
                    (r) => Text(
                      r.entries
                          .where((e) => e.value.isNotEmpty)
                          .map((e) => '${e.key}: ${e.value}')
                          .join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  )
                  .toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildMappingStep() {
    if (_headers.isEmpty) {
      return const Text('Upload a CSV file first.');
    }

    return Wrap(
      runSpacing: 12,
      spacing: 16,
      children: _targetColumns.map((col) {
        final target = col.$1;
        final required = target == 'Title' || target == 'Start Date';
        final current = _headers.contains(_mapping[target])
            ? _mapping[target]
            : null;
        return SizedBox(
          width: 240,
          child: DropdownButtonFormField<String?>(
            key: ValueKey('$target:$current:${_headers.join('|')}'),
            initialValue: current,
            isExpanded: true,
            decoration: InputDecoration(
              labelText: required ? '$target *' : target,
            ),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('— Skip —', overflow: TextOverflow.ellipsis),
              ),
              ..._headers.map(
                (h) => DropdownMenuItem<String?>(
                  value: h,
                  child: Text(h, overflow: TextOverflow.ellipsis),
                ),
              ),
            ],
            onChanged: (v) => setState(() => _mapping[target] = v),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildValidationStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _validationErrors.isNotEmpty
              ? 'Fix the errors below before importing.'
              : 'Ready to import $_validRowCount event(s)'
                    '${_skippedRowCount > 0 ? ' ($_skippedRowCount blank/banner row(s) skipped)' : ''}.',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        if (_validationErrors.isEmpty)
          const Text('No validation issues found.')
        else
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 160),
            child: ListView(
              shrinkWrap: true,
              children: _validationErrors
                  .map(
                    (e) =>
                        Text('• $e', style: const TextStyle(color: Colors.red)),
                  )
                  .toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildConfirmStep() {
    if (_importError != null) {
      return Text(
        'Import failed: $_importError',
        style: const TextStyle(color: Colors.red),
      );
    }
    if (_result == null) {
      return Text(
        'Ready to import $_validRowCount event(s). Matching titles and dates '
        'will be updated. New events get unassigned crew slots unless '
        'marked “FYI only”.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Created: ${_result!.created}'),
        Text('Updated: ${_result!.updated}'),
        Text('Skipped: ${_result!.skipped}'),
        if (_result!.errors.isNotEmpty) ...[
          const SizedBox(height: 8),
          const Text('Errors:', style: TextStyle(fontWeight: FontWeight.bold)),
          ..._result!.errors.map((e) => Text('• $e')),
        ],
      ],
    );
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
      withData: true,
    );
    if (!mounted || result == null || result.files.single.bytes == null) return;

    final file = result.files.single;
    try {
      final text = utf8.decode(file.bytes!);
      setState(() => _loadCsvText(text, fileName: file.name));
    } on FormatException {
      setState(() {
        _fileName = file.name;
        _headers = [];
        _rows = [];
        _parseError =
            'Could not read "${file.name}" as UTF-8 CSV. Export the spreadsheet as .csv first.';
      });
    }
  }

  void _loadCsvText(String text, {String? fileName}) {
    final parsed = CrewCalendarCsv.parseCsvText(text);
    _fileName = fileName;
    _headers = parsed.headers;
    _rows = parsed.rows;
    _parseError = parsed.rows.isEmpty ? 'No data rows found in CSV.' : null;
    _result = null;
    _importError = null;

    final lowerToHeader = {for (final h in _headers) h.toLowerCase(): h};
    for (final col in _targetColumns) {
      String? match;
      for (final alias in col.$2) {
        if (lowerToHeader.containsKey(alias)) {
          match = lowerToHeader[alias];
          break;
        }
      }
      _mapping[col.$1] = match;
    }
  }

  void _validate() {
    final errors = <String>[];
    final seen = <(String, DateTime)>{};
    var valid = 0;
    var skipped = 0;

    for (final parsed in CrewCalendarCsv.parseRows(_mappedRows())) {
      switch (parsed) {
        case CsvSkip():
          skipped++;
        case CsvError(:final message):
          errors.add(message);
        case CsvEvent(:final event):
          if (!seen.add((event.name, event.date))) {
            errors.add(
              'Duplicate row: ${event.name} (${CrewCalendarCsv.formatDate(event.date)})',
            );
            continue;
          }
          valid++;
      }
    }

    setState(() {
      _validationErrors = errors;
      _validRowCount = valid;
      _skippedRowCount = skipped;
    });
  }

  List<Map<String, String>> _mappedRows() {
    return _rows.map((source) {
      final mapped = <String, String>{};
      for (final entry in _mapping.entries) {
        final col = entry.value;
        mapped[entry.key] = col == null ? '' : (source[col] ?? '');
      }
      return mapped;
    }).toList();
  }

  Future<void> _next() async {
    if (_step < 3) {
      if (_step == 1) _validate();
      setState(() => _step++);
      return;
    }

    setState(() {
      _importing = true;
      _importError = null;
    });
    try {
      final repo = ref.read(crewAssignmentRepositoryProvider);
      final result = await repo.importCalendar(_mappedRows());
      final audit = widget.auditService ?? AuditService();
      unawaited(
        audit.log(
          action: 'import_calendar',
          entityType: 'race_calendar',
          entityId: _fileName ?? 'calendar.csv',
          category: 'crew',
          details: {
            'created': result.created,
            'updated': result.updated,
            'skipped': result.skipped,
            'errors': result.errors.length,
          },
        ),
      );
      if (!mounted) return;
      setState(() {
        _importing = false;
        _result = result;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _importError = '$e';
      });
    }
  }
}
