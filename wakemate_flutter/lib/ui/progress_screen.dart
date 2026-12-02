import 'dart:math';
import 'package:flutter/material.dart';
import '../core/gamification.dart';
import 'app_env.dart';
import 'theme.dart';

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});

  IconData _icon(Badge b) => switch (b) {
        Badge.firstWake => Icons.wb_twilight,
        Badge.streak3 || Badge.streak7 || Badge.streak30 => Icons.local_fire_department,
        Badge.puzzles50 || Badge.puzzles250 => Icons.extension,
        Badge.clean25 => Icons.verified,
        Badge.climber => Icons.trending_up,
      };

  @override
  Widget build(BuildContext context) {
    final env = AppScope.of(context);
    return ListenableBuilder(
      listenable: env.state,
      builder: (context, _) {
        final s = env.state;
        final days = s.completions.map((c) => c.date).toList();
        final alarmCount = s.completions.where((c) => c.kind == 'alarm').length;
        final xp = Gamification.totalXP(s.attempts, alarmCompletions: alarmCount, bonusCompletions: s.completions.length - alarmCount);
        final lvl = Gamification.level(xp);
        final st = Gamification.streak(days);
        final life = Gamification.lifetime(s.attempts, days, alarmCompletions: alarmCount);
        final week = Gamification.weekly(s.attempts);
        final expected = s.alarms.where((a) => a.enabled).expand((a) => a.weekdays).toSet();
        final cons = Gamification.consistency(days, expected);
        final points = s.attempts.length <= 80 ? s.attempts : s.attempts.sublist(s.attempts.length - 80);
        final offsets = (s.profile?.skill.themeOffsets.entries.toList() ?? [])..sort((a, b) => b.value.compareTo(a.value));

        Widget stat(String t, String v) => Expanded(
              child: Column(children: [
                Text(v, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
                Text(t, style: Theme.of(context).textTheme.bodySmall),
              ]),
            );

        return Scaffold(
          appBar: AppBar(title: const Text('Progress', style: TextStyle(fontWeight: FontWeight.bold))),
          body: ListView(padding: const EdgeInsets.all(16), children: [
            WMCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text('Level ${lvl.level}', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)),
                  const Spacer(),
                  Text('$xp XP'),
                ]),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: lvl.progress.clamp(0.0, 1.0), color: WM.sunrise, minHeight: 6, borderRadius: BorderRadius.circular(3)),
                const SizedBox(height: 14),
                Row(children: [
                  stat('Streak', '${st.current}'),
                  stat('Best', '${st.best}'),
                  stat('Consistency', cons == null ? '–' : '${(cons * 100).round()}%'),
                ]),
              ]),
            ),
            const SizedBox(height: 14),
            WMCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Puzzle rating', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (points.length < 2)
                  Text('Solve a few puzzles to see your trend.', style: Theme.of(context).textTheme.bodySmall)
                else
                  Semantics(
                    label: 'Rating chart from ${points.first.ratingBefore.round()} to ${points.last.ratingAfter.round()}',
                    child: SizedBox(
                      height: 160,
                      width: double.infinity,
                      child: CustomPaint(painter: _LinePainter(points.map((a) => a.ratingAfter).toList())),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 14),
            WMCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('This week', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 6),
                Text('${week.solved} of ${week.attempted} puzzles solved'),
                if (week.solved > 0) Text('Average ${week.averageSeconds.round()} s per solve'),
                if (week.attempted > 0) Text('Rating ${week.ratingChange >= 0 ? '+' : ''}${week.ratingChange.round()}'),
                if (week.strongestTheme != null) Text('Strongest: ${ThemeGlossary.displayName(week.strongestTheme!)}'),
                if (week.weakestTheme != null) Text('Worth practising: ${ThemeGlossary.displayName(week.weakestTheme!)}'),
              ]),
            ),
            const SizedBox(height: 14),
            WMCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Tactical themes', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (offsets.isEmpty) Text('Appears after a few puzzles.', style: Theme.of(context).textTheme.bodySmall),
                for (final e in offsets)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(children: [
                      SizedBox(width: 120, child: Text(ThemeGlossary.displayName(e.key), overflow: TextOverflow.ellipsis)),
                      Expanded(
                        child: LayoutBuilder(builder: (context, c) {
                          final half = c.maxWidth / 2;
                          final w = (e.value.abs() / 200).clamp(0.0, 1.0) * half;
                          return SizedBox(
                            height: 14,
                            child: Stack(children: [
                              Positioned(left: half - 0.5, top: 0, bottom: 0, child: Container(width: 1, color: Colors.grey)),
                              Positioned(
                                left: e.value >= 0 ? half : half - w,
                                width: max(w, 2),
                                top: 2,
                                bottom: 2,
                                child: Container(decoration: BoxDecoration(color: e.value >= 0 ? WM.sunrise : WM.coral, borderRadius: BorderRadius.circular(3))),
                              ),
                            ]),
                          );
                        }),
                      ),
                    ]),
                  ),
                if (offsets.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('Right of centre = stronger than your overall rating. Weaker themes show up a little more often.',
                        style: Theme.of(context).textTheme.bodySmall),
                  ),
              ]),
            ),
            const SizedBox(height: 14),
            WMCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Badges', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                Wrap(spacing: 12, runSpacing: 12, children: [
                  for (final b in Badge.values)
                    Builder(builder: (context) {
                      final on = b.isEarned(life);
                      return Semantics(
                        label: '${b.title}, ${on ? 'earned' : 'locked'}. ${b.detail}',
                        child: Opacity(
                          opacity: on ? 1 : 0.5,
                          child: SizedBox(
                            width: 150,
                            child: Row(children: [
                              Icon(on ? _icon(b) : Icons.lock, color: on ? WM.sunrise : Colors.grey),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(b.title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                                  Text(b.detail, style: const TextStyle(fontSize: 10)),
                                ]),
                              ),
                            ]),
                          ),
                        ),
                      );
                    }),
                ]),
              ]),
            ),
          ]),
        );
      },
    );
  }
}

class _LinePainter extends CustomPainter {
  final List<double> values;
  _LinePainter(this.values);

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) return;
    final lo = values.reduce(min), hi = values.reduce(max);
    final range = max(hi - lo, 10.0);
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height - 8 - (values[i] - lo) / range * (size.height - 16);
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = WM.sunrise
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) => old.values != values;
}
