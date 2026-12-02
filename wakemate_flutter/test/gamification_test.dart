import 'package:flutter_test/flutter_test.dart';
import 'package:wakemate/core/gamification.dart';
import 'package:wakemate/data/models.dart';

DateTime d(int m, int day, [int h = 12]) => DateTime(2026, m, day, h);

AttemptRecord attempt(bool solved, String theme, int day, {int wrong = 0}) => AttemptRecord(
    puzzleId: 'x', date: d(11, day), solved: solved, wrongMoves: wrong, hintsUsed: 0, seconds: 20,
    puzzleRating: 1000, themes: [theme], ratingBefore: 1000, ratingAfter: 1000);

void main() {
  test('streak counts consecutive days', () {
    final days = [d(11, 25), d(11, 26), d(11, 27)];
    expect(Gamification.streak(days, today: d(11, 27)).current, 3);
  });

  test('streak survives until today\'s alarm has rung', () {
    final days = [d(11, 25), d(11, 26), d(11, 27)];
    expect(Gamification.streak(days, today: d(11, 28, 6)).current, 3);
    expect(Gamification.streak(days, today: d(11, 29)).current, 0);
  });

  test('best streak survives a gap', () {
    final s = Gamification.streak([d(11, 1), d(11, 2), d(11, 3), d(11, 4), d(11, 10)], today: d(11, 10));
    expect(s.best, 4);
    expect(s.current, 1);
  });

  test('levels', () {
    expect(Gamification.level(0).level, 1);
    expect(Gamification.level(50).level, 2);
    expect(Gamification.level(50).progress, closeTo(0, 0.001));
  });

  test('XP rewards clean solves', () {
    expect(Gamification.totalXP([attempt(true, 'a', 1)], alarmCompletions: 0, bonusCompletions: 0), 15);
    expect(Gamification.totalXP([attempt(true, 'a', 1, wrong: 1)], alarmCompletions: 0, bonusCompletions: 0), 10);
  });

  test('badges', () {
    final s = LifetimeStats()..bestStreak = 7..completions = 7;
    expect(Badge.streak7.isEarned(s), true);
    expect(Badge.firstWake.isEarned(s), true);
    expect(Badge.streak30.isEarned(s), false);
  });

  test('weekly summary finds strongest and weakest themes', () {
    final list = [
      attempt(true, 'fork', 24), attempt(true, 'fork', 25), attempt(true, 'fork', 26),
      attempt(false, 'pin', 24), attempt(false, 'pin', 25), attempt(true, 'pin', 26),
    ];
    final w = Gamification.weekly(list, now: d(11, 27));
    expect(w.solved, 4);
    expect(w.attempted, 6);
    expect(w.strongestTheme, 'fork');
    expect(w.weakestTheme, 'pin');
  });

  test('consistency over a full window', () {
    final days = [for (var i = 0; i < 14; i++) d(11, 27 - i)];
    expect(Gamification.consistency(days, {}, today: d(11, 27)), 1.0);
  });

  // 27 Nov 2026 is a Friday.
  AlarmSpec spec({bool enabled = true}) =>
      AlarmSpec(id: 1, hour: 7, minute: 0, weekdays: [2, 3, 4, 5, 6], enabled: enabled);

  test('next alarm later today', () {
    expect(NextAlarm.upcoming(spec(), d(11, 27, 6)).first, DateTime(2026, 11, 27, 7));
  });

  test('next alarm skips the weekend', () {
    expect(NextAlarm.upcoming(spec(), d(11, 27, 8)).first, DateTime(2026, 11, 30, 7));
  });

  test('upcoming returns several occurrences in order', () {
    final u = NextAlarm.upcoming(spec(), d(11, 27, 8), count: 3);
    expect(u, [DateTime(2026, 11, 30, 7), DateTime(2026, 12, 1, 7), DateTime(2026, 12, 2, 7)]);
  });

  test('one-time alarm has a single occurrence and disabled has none', () {
    final once = AlarmSpec(id: 2, hour: 7, minute: 0, weekdays: [], enabled: true);
    expect(NextAlarm.upcoming(once, d(11, 27, 6), count: 5).length, 1);
    expect(NextAlarm.upcoming(spec(enabled: false), d(11, 27, 6)), isEmpty);
  });

  test('theme names read nicely', () {
    expect(ThemeGlossary.displayName('backRankMate'), 'Back rank mate');
    expect(ThemeGlossary.displayName('fork'), 'Fork');
  });
}
