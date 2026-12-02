import 'package:flutter_test/flutter_test.dart';
import 'package:wakemate/core/alarm_session.dart';

void main() {
  final now = DateTime(2026, 11, 27, 7);
  AlarmSession make([int n = 3]) => AlarmSession(alarmId: 1, requiredPuzzles: n, maxSnoozes: 2, startedAt: now);

  test('completes after the required puzzles', () {
    final s = make(2)..beganSolving();
    s.puzzleSolved();
    expect(s.isCompleted, false);
    s.puzzleSolved();
    expect(s.isCompleted, true);
  });

  test('snooze keeps progress', () {
    final s = make(3)..beganSolving();
    s.puzzleSolved();
    final until = s.snooze(const Duration(minutes: 5), now: now);
    expect(until, now.add(const Duration(minutes: 5)));
    expect(s.remainingPuzzles, 2);
  });

  test('snooze limit', () {
    final s = make();
    s.snooze(const Duration(minutes: 1), now: now);
    s.snooze(const Duration(minutes: 1), now: now);
    expect(() => s.snooze(const Duration(minutes: 1), now: now), throwsA(isA<SessionException>()));
  });

  test('system stop re-arms in 3 minutes', () {
    expect(make().systemStopped(now: now), now.add(const Duration(minutes: 3)));
  });

  test('cannot solve before solving', () {
    expect(() => make().puzzleSolved(), throwsA(isA<SessionException>()));
  });

  test('freshness: sessions from earlier mornings are not resumed', () {
    final s = make();
    expect(s.isFresh(now.add(const Duration(hours: 2))), true);
    expect(s.isFresh(now.add(const Duration(hours: 4))), false);
  });

  test('JSON round trip survives relaunch', () {
    final s = make()..snooze(const Duration(minutes: 2), now: now);
    final b = AlarmSession.fromJson(s.toJson());
    expect(b.toJson(), s.toJson());
    expect(b.phase, Phase.snoozed);
  });
}
