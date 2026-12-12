import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:raceday_domain/raceday_domain.dart';

import 'start_sequence_controller.dart';

/// Plays the horn sample and a heavy haptic for start signals, and a haptic
/// on each countdown alert.
class HornHapticEffects implements StartSequenceEffects {
  HornHapticEffects() : _player = AudioPlayer();

  final AudioPlayer _player;
  static const _gapBetweenHorns = Duration(seconds: 2);

  @override
  void onSignal(StartSignal signal) => horn(); // RRS 26: one sound each

  @override
  void onAlert(int secondsToStart) => unawaited(HapticFeedback.heavyImpact());

  @override
  void horn({int count = 1}) {
    unawaited(HapticFeedback.heavyImpact());
    for (var i = 0; i < count; i++) {
      if (i == 0) {
        unawaited(_play());
      } else {
        unawaited(Future<void>.delayed(_gapBetweenHorns * i, _play));
      }
    }
  }

  Future<void> _play() async {
    try {
      await _player.stop();
      await _player.play(AssetSource('racecalendar/horn.mp3'));
    } catch (_) {
      // Non-fatal: the haptic still fires.
    }
  }

  Future<void> dispose() => _player.dispose();
}
