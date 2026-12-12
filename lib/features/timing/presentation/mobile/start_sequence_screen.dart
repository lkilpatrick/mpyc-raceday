import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:noise_meter/noise_meter.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:raceday_domain/raceday_domain.dart';
import 'package:raceday_ui/raceday_ui.dart';

import '../../../boat_checkin/data/models/boat_checkin.dart';
import '../../../boat_checkin/presentation/boat_checkin_providers.dart';
import '../../../courses/data/models/fleet_broadcast.dart';
import '../../../courses/presentation/courses_providers.dart';
import '../../../demo/demo_gps_service.dart';
import '../../application/start_sequence_controller.dart';

class StartSequenceScreen extends ConsumerStatefulWidget {
  const StartSequenceScreen({super.key, required this.eventId});

  final String eventId;

  @override
  ConsumerState<StartSequenceScreen> createState() =>
      _StartSequenceScreenState();
}

class _StartSequenceScreenState extends ConsumerState<StartSequenceScreen> {
  final String _className = 'Fleet';
  final int _raceNumber = 1;

  StartSequenceController get _sequence =>
      ref.read(startSequenceControllerProvider(widget.eventId).notifier);

  // Demo GPS streaming
  DemoGpsService? _demoGps;

  // Horn listening state
  bool _listeningForHorn = false;
  bool _hornDetected = false;
  bool _micPermissionDenied = false;
  double _currentDb = 0;
  double _peakDb = 0;
  int _listenSecondsLeft = 120;
  Timer? _listenCountdown;
  StreamSubscription<NoiseReading>? _noiseSub;
  NoiseMeter? _noiseMeter;
  static const _hornThresholdDb = 100.0;

  @override
  void dispose() {
    // Cancel directly: setState is not allowed during dispose.
    unawaited(_noiseSub?.cancel());
    _listenCountdown?.cancel();
    _demoGps?.stopStreaming();
    super.dispose();
  }

  // ── Horn Listening ──

  Future<void> _startHornListening() async {
    final status = await Permission.microphone.request();
    if (!status.isGranted) {
      if (mounted) {
        setState(() => _micPermissionDenied = true);
      }
      return;
    }

    _noiseMeter = NoiseMeter();
    setState(() {
      _listeningForHorn = true;
      _hornDetected = false;
      _listenSecondsLeft = 120;
      _currentDb = 0;
      _peakDb = 0;
    });

    _listenCountdown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _listenSecondsLeft--);
      if (_listenSecondsLeft <= 0) {
        _stopHornListening();
      }
    });

    try {
      _noiseSub = _noiseMeter!.noise.listen((reading) {
        if (!mounted) return;
        final db = reading.meanDecibel;
        setState(() {
          _currentDb = db;
          if (db > _peakDb) _peakDb = db;
        });

        if (db >= _hornThresholdDb && !_hornDetected) {
          setState(() => _hornDetected = true);
          HapticFeedback.heavyImpact();
          _stopHornListening();
          // Auto-start the sequence when horn is detected
          if (ref
              .read(startSequenceControllerProvider(widget.eventId))
              .isIdle) {
            unawaited(_startSequence());
          }
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _listeningForHorn = false;
          _micPermissionDenied = true;
        });
      }
    }
  }

  void _stopHornListening() {
    _noiseSub?.cancel();
    _noiseSub = null;
    _listenCountdown?.cancel();
    _listenCountdown = null;
    if (mounted) {
      setState(() => _listeningForHorn = false);
    }
  }

  /// Start mock GPS streaming for demo races.
  Future<void> _startDemoGpsIfNeeded() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('race_events')
          .doc(widget.eventId)
          .get();
      if (doc.data()?['isDemo'] == true) {
        _demoGps = DemoGpsService();
        _demoGps!.startStreaming(widget.eventId);
      }
    } catch (_) {
      // Non-fatal
    }
  }

  /// Sync the start time to the race_events collection so all modes
  /// (skipper, crew, spectator) can see the live race timer.
  Future<void> _syncStartToRaceEvents(DateTime startTime) async {
    try {
      await FirebaseFirestore.instance
          .collection('race_events')
          .doc(widget.eventId)
          .update({
            'status': 'running',
            'startTime': Timestamp.fromDate(startTime),
            'startMethod': 'start_sequence',
          });
    } catch (_) {
      // Non-fatal — race_starts is the source of truth
    }
  }

  @override
  Widget build(BuildContext context) {
    final seq = ref.watch(startSequenceControllerProvider(widget.eventId));
    ref.listen(startSequenceControllerProvider(widget.eventId), (prev, next) {
      if (prev != null && !prev.isStarted && next.isStarted) {
        _onRaceStarted(next.sequence!.startTime);
      }
    });
    final running = seq.isCountingDown;
    final started = seq.isStarted;
    final isCountUp = started;
    final under10 = seq.isFinalCountdown;
    final clock = formatRaceClock(seq.timeToStart).replaceFirst('+', '');

    // Colors
    final c = context.raceColors;
    final bgColor = under10
        ? c.finalCountdownBackground
        : (started ? c.racingBackground : c.raceClockBackground);
    final textColor = Colors.white;

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: Column(
          children: [
            // Top bar
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Text(
                      'Race $_raceNumber — $_className',
                      style: TextStyle(
                        color: textColor,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),

            // Flag indicators
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _FlagIndicator(
                    label: 'CLASS',
                    active: seq.warningFlag,
                    color: c.classFlag,
                  ),
                  _FlagIndicator(
                    label: 'PREP',
                    active: seq.preparatoryFlag,
                    color: c.prepFlag,
                  ),
                  _FlagIndicator(
                    label: 'X FLAG',
                    active: seq.individualRecallFlag,
                    color: c.recallFlag,
                  ),
                  _FlagIndicator(
                    label: 'RACING',
                    active: started,
                    color: c.racing,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Mode label
            Text(
              started
                  ? 'RACING'
                  : (running
                        ? 'SEQUENCE RUNNING'
                        : (_listeningForHorn ? 'LISTENING FOR HORN' : 'READY')),
              style: TextStyle(
                color: textColor.withValues(alpha: 0.7),
                fontSize: 16,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 8),

            // Horn listening indicator
            if (_listeningForHorn && seq.isIdle)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    Icon(
                      _hornDetected ? Icons.check_circle : Icons.mic,
                      size: 48,
                      color: _hornDetected
                          ? Colors.green
                          : Colors.cyan.shade300,
                    ),
                    const SizedBox(height: 8),
                    // dB meter bar
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: LinearProgressIndicator(
                        value: (_currentDb / 120).clamp(0, 1),
                        minHeight: 16,
                        backgroundColor: Colors.white12,
                        valueColor: AlwaysStoppedAnimation(
                          _currentDb >= _hornThresholdDb
                              ? Colors.red
                              : _currentDb >= 70
                              ? Colors.orange
                              : Colors.cyan,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${_currentDb.toStringAsFixed(0)} dB',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 14,
                            color: Colors.white70,
                          ),
                        ),
                        Text(
                          'Peak: ${_peakDb.toStringAsFixed(0)} dB',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            color: Colors.white38,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_listenSecondsLeft ~/ 60}:${(_listenSecondsLeft % 60).toString().padLeft(2, '0')} remaining',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.white54,
                      ),
                    ),
                  ],
                ),
              ),

            // LARGE countdown/countup display
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isCountUp)
                      Text(
                        '+',
                        style: TextStyle(
                          color: Colors.green.shade300,
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    Text(
                      clock,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 120,
                        fontWeight: FontWeight.w900,
                        fontFamily: 'monospace',
                        letterSpacing: 4,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Control buttons
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Column(
                children: [
                  // Pre-start: horn listening + manual override
                  if (seq.isIdle && !_listeningForHorn) ...[
                    // Mic permission denied warning
                    if (_micPermissionDenied)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.orange.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Row(
                            children: [
                              Icon(
                                Icons.mic_off,
                                color: Colors.orange,
                                size: 20,
                              ),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Mic permission denied. Use Manual Start.',
                                  style: TextStyle(
                                    color: Colors.orange,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    // Listen for Horn button
                    SizedBox(
                      width: double.infinity,
                      height: 64,
                      child: FilledButton.icon(
                        onPressed: _startHornListening,
                        icon: const Icon(Icons.mic, size: 26),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.cyan.shade700,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        label: const Text(
                          'LISTEN FOR HORN',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Manual override
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: OutlinedButton.icon(
                        onPressed: _confirmManualStart,
                        icon: const Icon(
                          Icons.play_arrow,
                          color: Colors.white70,
                          size: 22,
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white70,
                          side: const BorderSide(color: Colors.white30),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        label: const Text(
                          'MANUAL START (Override)',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],

                  // Listening state: stop button
                  if (_listeningForHorn && seq.isIdle)
                    SizedBox(
                      width: double.infinity,
                      height: 56,
                      child: OutlinedButton.icon(
                        onPressed: _stopHornListening,
                        icon: const Icon(
                          Icons.stop,
                          color: Colors.white70,
                          size: 22,
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white70,
                          side: const BorderSide(color: Colors.white30),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        label: const Text(
                          'STOP LISTENING',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  if (!seq.isIdle) ...[
                    // Top row: General Recall + Postpone
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 56,
                            child: FilledButton(
                              onPressed: _generalRecall,
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.orange,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text(
                                'GENERAL\nRECALL',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SizedBox(
                            height: 56,
                            child: FilledButton(
                              onPressed: _postpone,
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.red,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              child: const Text(
                                'POSTPONE',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Full-width Individual Recall button
                    SizedBox(
                      width: double.infinity,
                      height: 64,
                      child: FilledButton.icon(
                        onPressed: _individualRecallSignal,
                        icon: const Icon(Icons.flag, color: Colors.black),
                        label: const Text(
                          'INDIVIDUAL RECALL',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: Colors.black,
                          ),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.yellow.shade700,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    // Advance to next signal (skip timer forward)
                    if (running)
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: FilledButton.icon(
                          onPressed: _sequence.advanceToNextSignal,
                          icon: const Icon(Icons.skip_next, size: 22),
                          label: Text(
                            'ADVANCE TO ${_nextSignalLabel(seq.nextSignal)}',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor: Colors.cyan.shade700,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                    if (running) const SizedBox(height: 12),
                    // Shorten Course + Abandon row
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 48,
                            child: FilledButton.icon(
                              onPressed: started ? _shortenCourse : null,
                              icon: const Icon(Icons.content_cut, size: 18),
                              label: const Text(
                                'SHORTEN\nCOURSE',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.teal,
                                disabledBackgroundColor: Colors.teal.withValues(
                                  alpha: 0.3,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SizedBox(
                            height: 48,
                            child: FilledButton.icon(
                              onPressed: _abandonRace,
                              icon: const Icon(Icons.cancel, size: 18),
                              label: const Text(
                                'ABANDON\nRACE',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: Colors.red,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _startSequence() =>
      _sequence.begin(raceNumber: _raceNumber, className: _className);

  /// Side effects other modes depend on once the gun goes.
  void _onRaceStarted(DateTime startTime) {
    // Sync to race_events so skipper/crew/spectator modes see the timer
    unawaited(_syncStartToRaceEvents(startTime));
    // Start demo GPS streaming if this is a demo event
    unawaited(_startDemoGpsIfNeeded());
  }

  /// Label for the next signal point the timer would advance to.
  String _nextSignalLabel(StartSignal? next) => switch (next) {
    StartSignal.preparatory => 'PREP (4:00)',
    StartSignal.oneMinute => 'PREP DOWN (1:00)',
    _ => 'START (0:00)',
  };

  Future<void> _generalRecall() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('General Recall?'),
        content: const Text('This will reset the start sequence.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Recall'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    await _sequence.generalRecall();
    _haptic();
  }

  Future<void> _individualRecallSignal() async {
    // Show boat selection dialog
    final checkinsAsync = ref.read(eventCheckinsProvider(widget.eventId));
    final checkins = checkinsAsync.value ?? [];

    final selected = await showDialog<List<BoatCheckin>>(
      context: context,
      builder: (dialogContext) => _RecallBoatPickerDialog(checkins: checkins),
    );
    if (selected == null || selected.isEmpty) return;

    await _sequence.individualRecall();

    // Send recall notification to selected boats via Firestore
    final batch = FirebaseFirestore.instance.batch();
    for (final boat in selected) {
      final notifRef = FirebaseFirestore.instance
          .collection('fleet_notifications')
          .doc();
      batch.set(notifRef, {
        'eventId': widget.eventId,
        'type': 'individual_recall',
        'sailNumber': boat.sailNumber,
        'boatName': boat.boatName,
        'memberId': boat.boatId,
        'message':
            'INDIVIDUAL RECALL: ${boat.sailNumber} — You were over the line at the start. Return and restart.',
        'createdAt': FieldValue.serverTimestamp(),
        'read': false,
      });
    }
    await batch.commit();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Recall sent to ${selected.length} boat(s): ${selected.map((b) => b.sailNumber).join(", ")}',
          ),
          backgroundColor: Colors.orange,
        ),
      );
    }
  }

  /// Rule 32 — Shorten Course (S Flag + 2 horns)
  Future<void> _shortenCourse() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Shorten Course?'),
        content: const Text(
          'Rule 32: Display S Flag with two sound signals.\n'
          'Boats shall finish between the nearest mark and the RC boat.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Shorten Course'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    ref.read(startSequenceEffectsProvider).horn(count: 2);

    // Broadcast to fleet
    await ref
        .read(coursesRepositoryProvider)
        .sendBroadcast(
          FleetBroadcast(
            id: '',
            eventId: widget.eventId,
            sentBy: 'RC',
            message:
                'SHORTENED COURSE — S Flag displayed. Finish at the nearest mark.',
            type: BroadcastType.shortenCourse,
            sentAt: DateTime.now(),
            deliveryCount: 0,
            target: BroadcastTarget.everyone,
            requiresAck: false,
          ),
        );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Shortened course broadcast sent'),
          backgroundColor: Colors.teal,
        ),
      );
    }
  }

  /// Rule 32.1 — Abandon Race (N Flag + 3 horns)
  Future<void> _abandonRace() async {
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Abandon Race — Select Reason'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, 'Too much wind'),
            child: const ListTile(
              leading: Icon(Icons.air, color: Colors.red),
              title: Text('Too Much Wind'),
              subtitle: Text('Unsafe conditions — wind exceeds limits'),
            ),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, 'Too little wind'),
            child: const ListTile(
              leading: Icon(Icons.cloud_off, color: Colors.amber),
              title: Text('Too Little Wind'),
              subtitle: Text('Insufficient wind to complete the race'),
            ),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, 'Shifting wind'),
            child: const ListTile(
              leading: Icon(Icons.explore, color: Colors.orange),
              title: Text('Shifting Wind'),
              subtitle: Text('Wind direction too unstable for fair racing'),
            ),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, 'Safety concern'),
            child: const ListTile(
              leading: Icon(Icons.warning, color: Colors.red),
              title: Text('Safety Concern'),
              subtitle: Text('Other safety issue requiring abandonment'),
            ),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, 'Other'),
            child: const ListTile(
              leading: Icon(Icons.more_horiz, color: Colors.grey),
              title: Text('Other'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
          ),
        ],
      ),
    );
    if (reason == null) return;

    // 3 horns for abandonment; sequence back to idle
    _sequence.abandon();

    // Determine broadcast type
    final broadcastType = switch (reason) {
      'Too much wind' => BroadcastType.abandonTooMuchWind,
      'Too little wind' => BroadcastType.abandonTooLittleWind,
      _ => BroadcastType.abandonment,
    };

    // Broadcast to fleet
    await ref
        .read(coursesRepositoryProvider)
        .sendBroadcast(
          FleetBroadcast(
            id: '',
            eventId: widget.eventId,
            sentBy: 'RC',
            message:
                'RACE ABANDONED — N Flag displayed. Reason: $reason. All boats return to harbor.',
            type: broadcastType,
            sentAt: DateTime.now(),
            deliveryCount: 0,
            target: BroadcastTarget.everyone,
            requiresAck: false,
          ),
        );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Race abandoned: $reason'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  /// AP Flag — Postpone (2 horns)
  Future<void> _postpone() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Postpone Race?'),
        content: const Text(
          'AP Flag will be displayed with two sound signals.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Postpone'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    // AP with 2 horns; sequence back to idle
    await _sequence.postpone();

    // Broadcast to fleet
    await ref
        .read(coursesRepositoryProvider)
        .sendBroadcast(
          FleetBroadcast(
            id: '',
            eventId: widget.eventId,
            sentBy: 'RC',
            message:
                'RACE POSTPONED — AP Flag displayed. Stand by for further instructions.',
            type: BroadcastType.postponement,
            sentAt: DateTime.now(),
            deliveryCount: 0,
            target: BroadcastTarget.everyone,
            requiresAck: false,
          ),
        );

    _haptic();
  }

  Future<void> _confirmManualStart() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Manual Start?'),
        content: const Text(
          'Start the sequence now without horn detection.\n'
          'This will be recorded as a manual override.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.green),
            child: const Text('START NOW'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      unawaited(_startSequence());
    }
  }

  void _haptic() {
    HapticFeedback.heavyImpact();
  }
}

/// Multi-select dialog for picking boats to recall.
class _RecallBoatPickerDialog extends StatefulWidget {
  const _RecallBoatPickerDialog({required this.checkins});

  final List<BoatCheckin> checkins;

  @override
  State<_RecallBoatPickerDialog> createState() =>
      _RecallBoatPickerDialogState();
}

class _RecallBoatPickerDialogState extends State<_RecallBoatPickerDialog> {
  final Set<String> _selectedIds = {};

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Select Boats to Recall'),
      content: SizedBox(
        width: double.maxFinite,
        height: 400,
        child: widget.checkins.isEmpty
            ? const Center(child: Text('No boats checked in'))
            : ListView.builder(
                itemCount: widget.checkins.length,
                itemBuilder: (_, i) {
                  final c = widget.checkins[i];
                  final isSelected = _selectedIds.contains(c.id);
                  return CheckboxListTile(
                    value: isSelected,
                    onChanged: (v) {
                      setState(() {
                        if (v == true) {
                          _selectedIds.add(c.id);
                        } else {
                          _selectedIds.remove(c.id);
                        }
                      });
                    },
                    title: Text(
                      '${c.sailNumber} — ${c.boatName}',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    subtitle: Text(c.skipperName),
                    secondary: CircleAvatar(
                      backgroundColor: isSelected
                          ? Colors.orange
                          : Colors.grey.shade300,
                      child: Text(
                        c.sailNumber.length > 3
                            ? c.sailNumber.substring(c.sailNumber.length - 3)
                            : c.sailNumber,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isSelected ? Colors.white : Colors.black,
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _selectedIds.isEmpty
              ? null
              : () {
                  final selected = widget.checkins
                      .where((c) => _selectedIds.contains(c.id))
                      .toList();
                  Navigator.pop(context, selected);
                },
          style: FilledButton.styleFrom(backgroundColor: Colors.orange),
          child: Text('Recall ${_selectedIds.length} Boat(s)'),
        ),
      ],
    );
  }
}

class _FlagIndicator extends StatelessWidget {
  const _FlagIndicator({
    required this.label,
    required this.active,
    required this.color,
  });

  final String label;
  final bool active;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: active ? color : Colors.grey.shade800,
            border: Border.all(
              color: active ? color : Colors.grey.shade600,
              width: 2,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            color: active ? Colors.white : Colors.grey,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
