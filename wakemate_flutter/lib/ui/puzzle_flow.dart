import 'dart:async';
import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import '../core/gamification.dart';
import '../services/wake_session.dart';
import 'app_env.dart';
import 'board_view.dart';
import 'theme.dart';

/// The puzzle UI shared by alarms, daily challenge, practice and the onboarding assessment.
class PuzzleFlow extends StatefulWidget {
  final WakeSessionController controller;
  final String kind; // alarm | daily | practice | assessment
  final VoidCallback onFinished;
  const PuzzleFlow({super.key, required this.controller, required this.kind, required this.onFinished});

  @override
  State<PuzzleFlow> createState() => _PuzzleFlowState();
}

class _PuzzleFlowState extends State<PuzzleFlow> {
  Stage? _lastStage;
  late AppEnv _env; // cached: looking up inherited widgets inside dispose() is not allowed

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChange);
    widget.controller.start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _env = AppScope.of(context);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChange);
    _env.stopAmbient();
    super.dispose();
  }

  void _onChange() {
    final env = _env;
    final s = widget.controller.stage;
    if (s != _lastStage) {
      if (s == Stage.solving && env.state.ambient) env.startAmbient();
      if (s == Stage.celebrating || s == Stage.failed) env.stopAmbient();
      _lastStage = s;
    }
  }

  String get _doneTitle => switch (widget.kind) {
        'alarm' => "You're up.",
        'daily' => 'Daily challenge done.',
        'assessment' => 'All set.',
        _ => 'Nice session.',
      };

  @override
  Widget build(BuildContext context) {
    final env = AppScope.of(context);
    final c = widget.controller;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        switch (c.stage) {
          case Stage.loading:
            return const Center(child: CircularProgressIndicator());
          case Stage.failed:
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(c.failure ?? 'Something went wrong.', textAlign: TextAlign.center),
                  const SizedBox(height: 16),
                  WMButton('Try again', onPressed: c.retry),
                ]),
              ),
            );
          case Stage.celebrating:
            final streak = Gamification.streak(env.state.completions.map((e) => e.date).toList()).current;
            return Celebration(
              title: _doneTitle,
              count: c.session.requiredPuzzles,
              note: widget.kind == 'alarm' ? MotivationalMessages.afterAlarm(streak) : null,
              routineMinutes: widget.kind == 'alarm' ? env.state.routineMinutes : 0,
              onDone: widget.onFinished,
            );
          case Stage.solving:
            return _solving(context, env, c);
        }
      },
    );
  }

  Widget _solving(BuildContext context, AppEnv env, WakeSessionController c) {
    return SafeArea(
      child: Column(children: [
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Semantics(
            label: '${c.session.solved} of ${c.session.requiredPuzzles} puzzles solved',
            child: Row(children: [
              for (var i = 0; i < c.session.requiredPuzzles; i++)
                Expanded(
                  child: Container(
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: i < c.session.solved ? WM.sunrise : Theme.of(context).colorScheme.onSurface.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        Text(c.sideToMoveIsWhite ? 'White to move' : 'Black to move',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 16),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: BoardView(
              fen: c.fen,
              hintSquare: c.hintSquare,
              theme: BoardTheme.named(env.state.boardTheme),
              haptics: env.state.haptics,
              onMove: (uci) => c.submitMove(uci),
            ),
          ),
        ),
        SizedBox(
          height: 36,
          child: Center(
            child: Text(c.message ?? '',
                style: const TextStyle(color: WM.coral, fontSize: 17, fontWeight: FontWeight.w600)),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Wrap(spacing: 12, children: [
            WMSoftButton('Hint', icon: Icons.lightbulb_outline, onPressed: c.hint),
            if (c.canSkip) WMSoftButton('Skip this one', onPressed: c.skip),
            if (widget.kind == 'alarm')
              WMSoftButton('Snooze', icon: Icons.snooze, onPressed: () async {
                if (await c.snooze()) {
                  await env.alarms.stopRinging(c.session.alarmId);
                  widget.onFinished();
                }
              })
            else
              WMSoftButton('Close', onPressed: widget.onFinished),
          ]),
        ),
      ]),
    );
  }
}

class Celebration extends StatefulWidget {
  final String title;
  final int count;
  final String? note;
  final int routineMinutes;
  final VoidCallback onDone;
  const Celebration(
      {super.key, required this.title, required this.count, this.note, this.routineMinutes = 0, required this.onDone});

  @override
  State<Celebration> createState() => _CelebrationState();
}

class _CelebrationState extends State<Celebration> with SingleTickerProviderStateMixin {
  late final AnimationController _a = AnimationController(vsync: this, duration: const Duration(milliseconds: 800));

  @override
  void initState() {
    super.initState();
    _a.forward();
  }

  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.of(context).disableAnimations;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Spacer(),
          ScaleTransition(
            scale: reduce ? const AlwaysStoppedAnimation(1.0) : CurvedAnimation(parent: _a, curve: Curves.elasticOut),
            child: Container(
              width: 140,
              height: 140,
              decoration: const BoxDecoration(gradient: WM.gradient, shape: BoxShape.circle),
              child: const Icon(Icons.wb_sunny, size: 72, color: Colors.white),
            ),
          ),
          const SizedBox(height: 24),
          Text(widget.title, style: Theme.of(context).textTheme.headlineLarge?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('${widget.count} puzzle${widget.count == 1 ? '' : 's'} solved.'),
          if (widget.note != null) ...[const SizedBox(height: 8), Text(widget.note!, textAlign: TextAlign.center)],
          if (widget.routineMinutes > 0) ...[const SizedBox(height: 16), RoutineTimer(minutes: widget.routineMinutes)],
          const Spacer(),
          SizedBox(width: double.infinity, child: WMButton('Start my day', onPressed: widget.onDone)),
          const SizedBox(height: 24),
        ]),
      ),
    );
  }
}

/// Optional post-alarm routine countdown. A short alarm rings when it ends, even if the app is closed.
class RoutineTimer extends StatefulWidget {
  final int minutes;
  const RoutineTimer({super.key, required this.minutes});
  @override
  State<RoutineTimer> createState() => _RoutineTimerState();
}

class _RoutineTimerState extends State<RoutineTimer> {
  DateTime? _ends;
  Timer? _t;

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  void _start() {
    final ends = DateTime.now().add(Duration(minutes: widget.minutes));
    AppScope.of(context).alarms.scheduleRoutine(ends);
    setState(() => _ends = ends);
    _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  Widget build(BuildContext context) {
    if (_ends == null) return WMSoftButton('Start ${widget.minutes}-min routine timer', onPressed: _start);
    final left = _ends!.difference(DateTime.now()).inSeconds.clamp(0, 1 << 30);
    return Text('${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}',
        style: Theme.of(context).textTheme.headlineMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]));
  }
}
