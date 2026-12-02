import 'dart:math';
import '../data/models.dart';

DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

/// App weekday numbering: 1 = Sunday ... 7 = Saturday (Dart's DateTime: Mon = 1 ... Sun = 7).
int appWeekday(DateTime d) => d.weekday % 7 + 1;

class WeeklySummary {
  int solved = 0;
  int attempted = 0;
  double averageSeconds = 0;
  double ratingChange = 0;
  String? strongestTheme;
  String? weakestTheme;
}

class LifetimeStats {
  int completions = 0;
  int bestStreak = 0;
  int solvedPuzzles = 0;
  int cleanSolves = 0;
  double ratingGain = 0;
}

enum Badge {
  firstWake('First sunrise', 'Finish your first wake-up.'),
  streak3('Three in a row', 'Wake up with puzzles 3 days running.'),
  streak7('Full week', 'A 7-day streak.'),
  streak30('Month of mornings', 'A 30-day streak.'),
  puzzles50('50 puzzles', 'Solve 50 puzzles.'),
  puzzles250('250 puzzles', 'Solve 250 puzzles.'),
  clean25('Clean sweep', '25 puzzles with no mistakes or hints.'),
  climber('Climber', 'Gain 100 puzzle rating points.');

  final String title;
  final String detail;
  const Badge(this.title, this.detail);

  bool isEarned(LifetimeStats s) => switch (this) {
        Badge.firstWake => s.completions >= 1,
        Badge.streak3 => s.bestStreak >= 3,
        Badge.streak7 => s.bestStreak >= 7,
        Badge.streak30 => s.bestStreak >= 30,
        Badge.puzzles50 => s.solvedPuzzles >= 50,
        Badge.puzzles250 => s.solvedPuzzles >= 250,
        Badge.clean25 => s.cleanSolves >= 25,
        Badge.climber => s.ratingGain >= 100,
      };
}

class AlarmSpec {
  final int id;
  final int hour;
  final int minute;
  final List<int> weekdays;
  final bool enabled;
  const AlarmSpec({required this.id, required this.hour, required this.minute, required this.weekdays, required this.enabled});
  factory AlarmSpec.of(AlarmModel a) =>
      AlarmSpec(id: a.id, hour: a.hour, minute: a.minute, weekdays: a.weekdays, enabled: a.enabled);
}

class NextAlarm {
  /// Upcoming occurrences after [now]. Empty weekday list = one-time (a single occurrence).
  static List<DateTime> upcoming(AlarmSpec s, DateTime now, {int count = 1}) {
    if (!s.enabled) return [];
    final days = s.weekdays.toSet();
    final out = <DateTime>[];
    for (var offset = 0; offset <= 14 && out.length < count; offset++) {
      final base = addDays(now, offset);
      final candidate = DateTime(base.year, base.month, base.day, s.hour, s.minute);
      if (!candidate.isAfter(now)) continue;
      if (days.isEmpty || days.contains(appWeekday(candidate))) {
        out.add(candidate);
        if (days.isEmpty) break; // one-time
      }
    }
    return out;
  }

  static ({int id, DateTime date})? next(List<AlarmSpec> specs, DateTime now) {
    ({int id, DateTime date})? best;
    for (final s in specs) {
      final u = upcoming(s, now);
      if (u.isEmpty) continue;
      if (best == null || u.first.isBefore(best.date)) best = (id: s.id, date: u.first);
    }
    return best;
  }
}

class Gamification {
  /// Current streak counts today if done, otherwise yesterday, so a morning you haven't
  /// reached yet never shows as a broken streak.
  static ({int current, int best}) streak(List<DateTime> completionDays, {DateTime? today}) {
    final days = completionDays.map(dayOf).toSet();
    final t = dayOf(today ?? DateTime.now());
    var cursor = days.contains(t) ? t : addDays(t, -1);
    var current = 0;
    while (days.contains(cursor)) {
      current++;
      cursor = addDays(cursor, -1);
    }
    var best = 0, run = 0;
    DateTime? prev;
    final sorted = days.toList()..sort();
    for (final d in sorted) {
      if (prev != null && addDays(prev, 1) == d) {
        run++;
      } else {
        run = 1;
      }
      best = max(best, run);
      prev = d;
    }
    return (current: current, best: max(best, current));
  }

  static int totalXP(List<AttemptRecord> attempts, {required int alarmCompletions, required int bonusCompletions}) {
    var xp = 0;
    for (final a in attempts) {
      if (a.solved) xp += 10 + (a.isClean ? 5 : 0);
    }
    return xp + 20 * alarmCompletions + 10 * bonusCompletions;
  }

  static ({int level, double progress}) level(int xp) {
    final l = sqrt(max(0, xp) / 50).floor() + 1;
    final start = 50 * (l - 1) * (l - 1);
    final end = 50 * l * l;
    return (level: l, progress: (xp - start) / (end - start));
  }

  static LifetimeStats lifetime(List<AttemptRecord> attempts, List<DateTime> completionDays,
      {required int alarmCompletions, DateTime? today}) {
    final s = LifetimeStats();
    s.completions = alarmCompletions;
    s.bestStreak = streak(completionDays, today: today).best;
    s.solvedPuzzles = attempts.where((a) => a.solved).length;
    s.cleanSolves = attempts.where((a) => a.isClean).length;
    if (attempts.isNotEmpty) {
      final sorted = [...attempts]..sort((a, b) => a.date.compareTo(b.date));
      s.ratingGain = sorted.last.ratingAfter - sorted.first.ratingBefore;
    }
    return s;
  }

  static WeeklySummary weekly(List<AttemptRecord> attempts, {DateTime? now}) {
    final n = now ?? DateTime.now();
    final recent = attempts.where((a) => !a.date.isBefore(n.subtract(const Duration(days: 7)))).toList()
      ..sort((a, b) => a.date.compareTo(b.date));
    final w = WeeklySummary()..attempted = recent.length;
    final solved = recent.where((a) => a.solved).toList();
    w.solved = solved.length;
    if (solved.isNotEmpty) w.averageSeconds = solved.map((a) => a.seconds).reduce((x, y) => x + y) / solved.length;
    if (recent.isNotEmpty) w.ratingChange = recent.last.ratingAfter - recent.first.ratingBefore;

    final tally = <String, List<int>>{}; // theme -> [solved, total]
    for (final a in recent) {
      for (final t in a.themes) {
        final v = tally.putIfAbsent(t, () => [0, 0]);
        v[1]++;
        if (a.solved) v[0]++;
      }
    }
    final rated = <({String theme, double rate})>[];
    tally.forEach((theme, v) {
      if (v[1] >= 3) rated.add((theme: theme, rate: v[0] / v[1]));
    });
    rated.sort((a, b) => a.rate != b.rate ? b.rate.compareTo(a.rate) : a.theme.compareTo(b.theme));
    if (rated.isNotEmpty) {
      w.strongestTheme = rated.first.theme;
      if (rated.last.theme != rated.first.theme) w.weakestTheme = rated.last.theme;
    }
    return w;
  }

  /// Share of expected mornings (last [windowDays]) completed. Today only counts once done.
  static double? consistency(List<DateTime> completionDays, Set<int> expectedWeekdays,
      {DateTime? today, int windowDays = 14}) {
    final done = completionDays.map(dayOf).toSet();
    final t = dayOf(today ?? DateTime.now());
    var expected = 0, hit = 0;
    for (var i = 0; i < windowDays; i++) {
      final d = addDays(t, -i);
      if (i == 0 && !done.contains(d)) continue;
      if (expectedWeekdays.isEmpty || expectedWeekdays.contains(appWeekday(d))) {
        expected++;
        if (done.contains(d)) hit++;
      }
    }
    return expected == 0 ? null : hit / expected;
  }
}

class MotivationalMessages {
  /// Warm, never guilt-based. Missing a day is not mentioned.
  static String afterAlarm(int streak) {
    if (streak <= 1) return 'Good start. Your brain is warmed up.';
    if (streak <= 4) return '$streak mornings in a row. Nice rhythm.';
    if (streak <= 13) return '$streak days running. This is becoming a habit.';
    return '$streak days. That\'s real consistency.';
  }
}

class ThemeGlossary {
  static String displayName(String theme) {
    final b = StringBuffer();
    for (var i = 0; i < theme.length; i++) {
      final c = theme[i];
      final upper = c.toUpperCase() == c && c.toLowerCase() != c;
      if (upper && i > 0) b.write(' ');
      b.write(i == 0 ? c.toUpperCase() : c.toLowerCase());
    }
    return b.toString();
  }

  static String? explain(String theme) => switch (theme) {
        'fork' => 'One piece attacks two or more enemy pieces at once, so the opponent can\'t save both.',
        'pin' => 'A piece can\'t move without exposing a more valuable piece behind it.',
        'skewer' => 'A valuable piece is forced to move and exposes a piece behind it.',
        'discoveredAttack' => 'Moving one piece uncovers an attack from another.',
        'backRankMate' => 'A rook or queen mates a king that is trapped behind its own pawns.',
        'mate' || 'mateIn1' || 'mateIn2' || 'mateIn3' => 'Look for forcing checks that leave the king with no escape.',
        'hangingPiece' => 'A piece is undefended and can simply be captured.',
        'trappedPiece' => 'A piece has no safe squares, so it can be won.',
        'deflection' => 'Force a defender away from the job it is doing.',
        'sacrifice' => 'Give up material now for a bigger gain, often a mating attack.',
        'advantage' => 'A strong move that leaves you clearly better.',
        _ => null,
      };
}
