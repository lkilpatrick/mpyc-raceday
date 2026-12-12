import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:raceday_domain/raceday_domain.dart' show HandicapSystem;
import 'package:url_launcher/url_launcher.dart';

import '../../application/race_results.dart';
import '../../data/models/timing_models.dart';
import '../timing_providers.dart';

class TimingResultsScreen extends ConsumerStatefulWidget {
  const TimingResultsScreen({super.key, required this.raceStartId});

  final String raceStartId;

  @override
  ConsumerState<TimingResultsScreen> createState() =>
      _TimingResultsScreenState();
}

class _TimingResultsScreenState extends ConsumerState<TimingResultsScreen> {
  HandicapSystem _system = HandicapSystem.phrfTimeOnTime;
  double _courseDistance = 3.0; // nautical miles, for time-on-distance

  @override
  Widget build(BuildContext context) {
    final finishesAsync = ref.watch(finishRecordsProvider(widget.raceStartId));
    final ratingsAsync = ref.watch(handicapRatingsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Race Results'),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'csv') _exportCsv();
              if (v == 'clipboard') _copyToClipboard();
              if (v == 'publish') _publishResults();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'publish', child: Text('Publish Results')),
              PopupMenuItem(value: 'csv', child: Text('Export CSV')),
              PopupMenuItem(
                value: 'clipboard',
                child: Text('Copy to Clipboard'),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // Handicap system toggle
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Time-on-Time'),
                  selected: _system == HandicapSystem.phrfTimeOnTime,
                  onSelected: (_) =>
                      setState(() => _system = HandicapSystem.phrfTimeOnTime),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Time-on-Distance'),
                  selected: _system == HandicapSystem.phrfTimeOnDistance,
                  onSelected: (_) => setState(
                    () => _system = HandicapSystem.phrfTimeOnDistance,
                  ),
                ),
                if (_system == HandicapSystem.phrfTimeOnDistance) ...[
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 80,
                    child: TextField(
                      decoration: const InputDecoration(
                        labelText: 'NM',
                        isDense: true,
                      ),
                      keyboardType: TextInputType.number,
                      onChanged: (v) {
                        final d = double.tryParse(v);
                        if (d != null) setState(() => _courseDistance = d);
                      },
                    ),
                  ),
                ],
              ],
            ),
          ),

          // Results table
          Expanded(
            child: finishesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (finishes) {
                final ratings = ratingsAsync.value ?? [];
                final results = _calculateResults(finishes, ratings);

                if (results.isEmpty) {
                  return const Center(child: Text('No finishes recorded.'));
                }

                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SingleChildScrollView(
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('Pos')),
                        DataColumn(label: Text('Sail #')),
                        DataColumn(label: Text('Class')),
                        DataColumn(label: Text('Elapsed')),
                        DataColumn(label: Text('Corrected')),
                        DataColumn(label: Text('Points')),
                      ],
                      rows: results.map((r) {
                        final elapsedStr = r.letterScore == LetterScore.finished
                            ? _formatDuration(r.elapsedSeconds)
                            : r.letterScore.name.toUpperCase();
                        final correctedStr =
                            r.correctedSeconds != null &&
                                r.letterScore == LetterScore.finished
                            ? _formatDuration(r.correctedSeconds!)
                            : '—';
                        return DataRow(
                          cells: [
                            DataCell(Text('${r.position}')),
                            DataCell(Text(r.sailNumber)),
                            DataCell(Text(r.boatClass)),
                            DataCell(Text(elapsedStr)),
                            DataCell(Text(correctedStr)),
                            DataCell(Text(r.pointsLabel)),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  List<RaceResultRow> _calculateResults(
    List<FinishRecord> finishes,
    List<HandicapRating> ratings,
  ) => computeRaceResults(
    finishes,
    ratings,
    system: _system,
    distanceNm: _courseDistance,
  );

  String _formatDuration(double seconds) {
    final dur = Duration(seconds: seconds.toInt());
    final h = dur.inHours;
    final m = dur.inMinutes % 60;
    final s = dur.inSeconds % 60;
    if (h > 0) {
      return '$h:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  Future<void> _publishResults() async {
    final finishes =
        ref.read(finishRecordsProvider(widget.raceStartId)).value ?? [];
    final ratings = ref.read(handicapRatingsProvider).value ?? [];
    final results = _calculateResults(finishes, ratings);

    final updatedRecords = results.map((r) {
      return r.finishRecord.copyWith(
        correctedSeconds: r.correctedSeconds,
        position: r.position,
      );
    }).toList();

    await ref
        .read(timingRepositoryProvider)
        .publishResults(widget.raceStartId, updatedRecords);

    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Results published!')));
    }
  }

  void _exportCsv() {
    final finishes =
        ref.read(finishRecordsProvider(widget.raceStartId)).value ?? [];
    final ratings = ref.read(handicapRatingsProvider).value ?? [];
    final results = _calculateResults(finishes, ratings);

    final buffer = StringBuffer();
    buffer.writeln('Position,Sail #,Class,Elapsed,Corrected,Points');
    for (final r in results) {
      final elapsed = r.letterScore == LetterScore.finished
          ? _formatDuration(r.elapsedSeconds)
          : r.letterScore.name.toUpperCase();
      final corrected = r.correctedSeconds != null
          ? _formatDuration(r.correctedSeconds!)
          : '';
      buffer.writeln(
        '${r.position},${r.sailNumber},${r.boatClass},$elapsed,$corrected,${r.pointsLabel}',
      );
    }

    final uri = Uri.dataFromString(
      buffer.toString(),
      mimeType: 'text/csv',
      encoding: utf8,
    );
    launchUrl(uri);
  }

  void _copyToClipboard() {
    final finishes =
        ref.read(finishRecordsProvider(widget.raceStartId)).value ?? [];
    final ratings = ref.read(handicapRatingsProvider).value ?? [];
    final results = _calculateResults(finishes, ratings);

    final buffer = StringBuffer();
    buffer.writeln('Pos\tSail #\tClass\tElapsed\tCorrected\tPoints');
    for (final r in results) {
      final elapsed = r.letterScore == LetterScore.finished
          ? _formatDuration(r.elapsedSeconds)
          : r.letterScore.name.toUpperCase();
      final corrected = r.correctedSeconds != null
          ? _formatDuration(r.correctedSeconds!)
          : '';
      buffer.writeln(
        '${r.position}\t${r.sailNumber}\t${r.boatClass}\t$elapsed\t$corrected\t${r.pointsLabel}',
      );
    }

    Clipboard.setData(ClipboardData(text: buffer.toString()));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Results copied to clipboard')),
    );
  }
}
