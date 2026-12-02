import 'package:flutter/material.dart';
import '../core/alarm_session.dart';
import '../data/models.dart';
import '../services/wake_session.dart';
import 'app_env.dart';
import 'puzzle_flow.dart';
import 'theme.dart';

/// Full-screen wake-up: ringing card first, then the puzzle flow.
class RingScreen extends StatefulWidget {
  final AppEnv env;
  final AlarmModel alarm;
  final AlarmSession session;
  const RingScreen({super.key, required this.env, required this.alarm, required this.session});

  @override
  State<RingScreen> createState() => _RingScreenState();
}

class _RingScreenState extends State<RingScreen> with SingleTickerProviderStateMixin {
  late final WakeSessionController _c;
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);
  bool _solving = false;

  @override
  void initState() {
    super.initState();
    final env = widget.env;
    _c = WakeSessionController(
      session: widget.session,
      skill: env.state.profile!.skill.copy(),
      mode: widget.alarm.difficulty,
      label: widget.alarm.label,
      snoozeFor: Duration(minutes: widget.alarm.snoozeMinutes),
      puzzles: env.puzzles,
      store: env.state,
      recorder: env.state,
      alarms: env.alarms,
    );
  }

  @override
  void dispose() {
    _pulse.dispose();
    _c.dispose();
    super.dispose();
  }

  Future<void> _snooze() async {
    if (await _c.snooze()) {
      await widget.env.alarms.stopRinging(widget.alarm.id); // silence only after the snooze is accepted
      if (mounted) Navigator.of(context).pop();
    } else {
      setState(() {});
    }
  }

  Future<void> _finish() async {
    final a = widget.alarm;
    if (a.weekdays.isEmpty) {
      a.enabled = false; // one-time alarm
      widget.env.state.upsertAlarm(a);
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: _solving
            ? PuzzleFlow(controller: _c, kind: 'alarm', onFinished: _finish)
            : _ringing(context),
      ),
    );
  }

  Widget _ringing(BuildContext context) {
    final a = widget.alarm;
    final left = a.maxSnoozes - _c.session.snoozeCount;
    final time = TimeOfDay(hour: a.hour, minute: a.minute).format(context);
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
            colors: [WM.navy, WM.navySoft, WM.coral], begin: Alignment.topCenter, end: Alignment.bottomCenter),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(children: [
            const Spacer(),
            ScaleTransition(
              scale: MediaQuery.of(context).disableAnimations
                  ? const AlwaysStoppedAnimation(1.0)
                  : Tween(begin: 1.0, end: 1.12).animate(_pulse),
              child: const Icon(Icons.wb_sunny, size: 84, color: WM.amber),
            ),
            const SizedBox(height: 16),
            Text(time, style: const TextStyle(fontSize: 64, fontWeight: FontWeight.bold, color: Colors.white)),
            Text(a.label.isEmpty ? 'Time to wake up' : a.label,
                style: const TextStyle(fontSize: 20, color: Colors.white70)),
            const SizedBox(height: 8),
            Text(
                '${_c.session.remainingPuzzles} puzzle${_c.session.remainingPuzzles == 1 ? '' : 's'} to go',
                style: const TextStyle(fontSize: 17, color: Colors.white70)),
            const Spacer(),
            SizedBox(
              width: double.infinity,
              child: WMButton('Wake up & solve', onPressed: () async {
                await widget.env.alarms.stopRinging(a.id); // quiet while solving; a follow-up stays armed
                setState(() => _solving = true);
              }),
            ),
            if (left > 0) ...[
              const SizedBox(height: 12),
              TextButton(
                onPressed: _snooze,
                child: Text('Snooze ${a.snoozeMinutes} min ($left left)',
                    style: const TextStyle(color: Colors.white, fontSize: 16)),
              ),
            ],
          ]),
        ),
      ),
    );
  }
}
