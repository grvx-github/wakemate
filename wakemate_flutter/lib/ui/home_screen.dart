import 'dart:async';
import 'package:flutter/material.dart';
import '../core/engine.dart';
import '../core/gamification.dart';
import '../data/models.dart';
import 'alarm_editor.dart';
import 'app_env.dart';
import 'puzzle_flow.dart';
import 'theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _openFlow(String kind, int count, MorningDifficulty mode) {
    final env = AppScope.of(context);
    final c = env.practice(kind: kind, count: count, mode: mode);
    Navigator.of(context).push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (ctx) => Scaffold(body: PuzzleFlow(controller: c, kind: kind, onFinished: () => Navigator.of(ctx).pop())),
    ));
  }

  String _countdown(DateTime d, DateTime now) {
    final m = d.difference(now).inMinutes.clamp(0, 1 << 30), h = m ~/ 60;
    return h > 0 ? 'in $h h ${m % 60} min' : 'in $m min';
  }

  String _days(AlarmModel a) {
    if (a.weekdays.isEmpty) return 'Once';
    if (a.weekdays.length == 7) return 'Every day';
    const n = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    return ([...a.weekdays]..sort()).map((d) => n[d - 1]).join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final env = AppScope.of(context);
    return ListenableBuilder(
      listenable: env.state,
      builder: (context, _) {
        final s = env.state;
        return Scaffold(
          appBar: AppBar(title: const Text('WakeMate', style: TextStyle(fontWeight: FontWeight.bold))),
          floatingActionButton: FloatingActionButton(
            backgroundColor: WM.sunrise,
            foregroundColor: Colors.white,
            tooltip: 'Add alarm',
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AlarmEditor())),
            child: const Icon(Icons.add),
          ),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            _hero(context, s.alarms),
            const SizedBox(height: 16),
            _progressCard(context, env),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              WMSoftButton('Daily challenge', icon: Icons.bolt, onPressed: () => _openFlow('daily', 1, MorningDifficulty.sharp)),
              const SizedBox(width: 12),
              WMSoftButton('Practice', icon: Icons.extension, onPressed: () => _openFlow('practice', 3, MorningDifficulty.balanced)),
            ]),
            const SizedBox(height: 20),
            Text('Alarms', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            if (s.alarms.isEmpty) const Text('No alarms yet.'),
            for (final a in s.alarms)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Dismissible(
                  key: ValueKey('alarm-${a.id}'),
                  direction: DismissDirection.endToStart,
                  background: Container(
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    decoration: BoxDecoration(color: WM.coral, borderRadius: BorderRadius.circular(20)),
                    child: const Icon(Icons.delete, color: Colors.white),
                  ),
                  onDismissed: (_) async {
                    s.deleteAlarm(a.id);
                    await env.alarms.removeAlarm(a.id);
                  },
                  child: WMCard(
                    child: InkWell(
                      onTap: () => Navigator.of(context)
                          .push(MaterialPageRoute<void>(builder: (_) => AlarmEditor(alarm: a))),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(TimeOfDay(hour: a.hour, minute: a.minute).format(context),
                                style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w600)),
                            Text('${a.label.isEmpty ? 'Alarm' : a.label} · ${_days(a)} · ${a.puzzleCount} puzzles',
                                style: Theme.of(context).textTheme.bodySmall),
                          ]),
                        ),
                        Switch(
                          value: a.enabled,
                          activeColor: WM.sunrise,
                          onChanged: (v) async {
                            a.enabled = v;
                            s.upsertAlarm(a);
                            await env.alarms.syncAll(s.alarms);
                          },
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 72),
          ]),
        );
      },
    );
  }

  Widget _hero(BuildContext context, List<AlarmModel> alarms) {
    final now = DateTime.now();
    final next = NextAlarm.next(alarms.map(AlarmSpec.of).toList(), now);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: WM.gradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: WM.coral.withOpacity(0.3), blurRadius: 14, offset: const Offset(0, 8))],
      ),
      child: Semantics(
        container: true,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Next alarm', style: TextStyle(color: Colors.white70, fontSize: 15)),
          if (next != null) ...[
            Text(TimeOfDay.fromDateTime(next.date).format(context),
                style: const TextStyle(fontSize: 54, fontWeight: FontWeight.bold, color: Colors.white)),
            Text('${const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][next.date.weekday - 1]} · ${_countdown(next.date, now)}',
                style: const TextStyle(color: Colors.white, fontSize: 15)),
          ] else ...[
            const Text('No alarm set', style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: Colors.white)),
            const Text('Tap + to add one.', style: TextStyle(color: Colors.white)),
          ],
        ]),
      ),
    );
  }

  Widget _progressCard(BuildContext context, AppEnv env) {
    final s = env.state;
    final days = s.completions.map((c) => c.date).toList();
    final streak = Gamification.streak(days).current;
    final alarmCount = s.completions.where((c) => c.kind == 'alarm').length;
    final xp = Gamification.totalXP(s.attempts, alarmCompletions: alarmCount, bonusCompletions: s.completions.length - alarmCount);
    final lvl = Gamification.level(xp);
    final goal = s.dailyGoal < 1 ? 1 : s.dailyGoal;
    final solved = s.solvedToday;
    return WMCard(
      child: Column(children: [
        Row(children: [
          Semantics(
            label: '$solved of $goal puzzles solved today',
            child: SizedBox(
              width: 64,
              height: 64,
              child: Stack(alignment: Alignment.center, children: [
                CircularProgressIndicator(
                    value: (solved / goal).clamp(0.0, 1.0), strokeWidth: 8, color: WM.sunrise,
                    backgroundColor: Theme.of(context).colorScheme.onSurface.withOpacity(0.1)),
                Text('$solved/$goal', style: const TextStyle(fontWeight: FontWeight.w600)),
              ]),
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.local_fire_department, color: WM.coral, size: 20),
                const SizedBox(width: 4),
                Text('$streak-day streak', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 17)),
              ]),
              if (s.profile != null) Text('Puzzle rating ${s.profile!.skill.rating.round()}'),
              if (s.profile?.gameRating != null)
                Text('Chess.com game rating ${s.profile!.gameRating}', style: Theme.of(context).textTheme.bodySmall),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Text('Level ${lvl.level}', style: const TextStyle(fontWeight: FontWeight.w600)),
          const Spacer(),
          Text('$xp XP', style: Theme.of(context).textTheme.bodySmall),
        ]),
        const SizedBox(height: 6),
        LinearProgressIndicator(value: lvl.progress.clamp(0.0, 1.0), color: WM.sunrise, minHeight: 6, borderRadius: BorderRadius.circular(3)),
      ]),
    );
  }
}
