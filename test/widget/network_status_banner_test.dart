import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mpyc_raceday/shared/widgets/network_status_banner.dart';

const _bannerText = 'You are offline — changes will sync when reconnected';

void main() {
  testWidgets('a stale offline result clears on the next recheck', (tester) async {
    var answer = [ConnectivityResult.none];
    final changes = StreamController<List<ConnectivityResult>>.broadcast();
    addTearDown(changes.close);
    await tester.pumpWidget(
      MaterialApp(
        home: NetworkStatusBanner(
          checkConnectivity: () async => answer,
          connectivityChanges: changes.stream,
          recheckInterval: const Duration(seconds: 1),
          child: const SizedBox(),
        ),
      ),
    );
    await tester.pump();
    expect(find.text(_bannerText), findsOneWidget);

    // The radio is back but no change event ever fires (hot restart case).
    answer = [ConnectivityResult.wifi];
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text(_bannerText), findsNothing);
  });

  testWidgets('a late initial check does not override a newer event', (tester) async {
    final initial = Completer<List<ConnectivityResult>>();
    final changes = StreamController<List<ConnectivityResult>>.broadcast();
    addTearDown(changes.close);
    await tester.pumpWidget(
      MaterialApp(
        home: NetworkStatusBanner(
          checkConnectivity: () => initial.future,
          connectivityChanges: changes.stream,
          child: const SizedBox(),
        ),
      ),
    );
    changes.add([ConnectivityResult.mobile]);
    await tester.pump();
    initial.complete([ConnectivityResult.none]);
    await tester.pump();
    expect(find.text(_bannerText), findsNothing);
  });

  testWidgets('going offline shows the banner and coming back hides it', (tester) async {
    final changes = StreamController<List<ConnectivityResult>>.broadcast();
    addTearDown(changes.close);
    var answer = [ConnectivityResult.wifi];
    await tester.pumpWidget(
      MaterialApp(
        home: NetworkStatusBanner(
          checkConnectivity: () async => answer,
          connectivityChanges: changes.stream,
          child: const SizedBox(),
        ),
      ),
    );
    await tester.pump();
    expect(find.text(_bannerText), findsNothing);
    answer = [ConnectivityResult.none];
    changes.add([ConnectivityResult.none]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(_bannerText), findsOneWidget);
    answer = [ConnectivityResult.wifi];
    changes.add([ConnectivityResult.wifi]);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(_bannerText), findsNothing);
  });
}
