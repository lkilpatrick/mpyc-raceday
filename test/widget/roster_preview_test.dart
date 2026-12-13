import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/features/admin/presentation/web/sync_dashboard_panel.dart';

void main() {
  const data = {
    'newCount': 2,
    'updatedCount': 0,
    'unchangedCount': 0,
    'heldCount': 1,
    'preview': 'preview-token',
    'review': [
      {'id': 'sample-3', 'reason': 'Shared email'},
    ],
  };

  for (final sample in [true, false]) {
    testWidgets('confirmation requires a real preview, sample=$sample', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RosterPreview(data: data, sample: sample),
          ),
        ),
      );
      expect(find.textContaining('2 new'), findsOneWidget);
      expect(find.text('sample-3 - Shared email'), findsOneWidget);
      expect(
        find.text('Confirm import'),
        sample ? findsNothing : findsOneWidget,
      );
    });
  }
}
