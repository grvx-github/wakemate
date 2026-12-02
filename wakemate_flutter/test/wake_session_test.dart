import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:wakemate/core/alarm_session.dart';
import 'package:wakemate/core/engine.dart';
import 'package:wakemate/data/puzzle.dart';
import 'package:wakemate/services/alarm_service.dart';
import 'package:wakemate/services/wake_session.dart';

class SamplePuzzleSource implements PuzzleSource {
  @override
  Future<List<Puzzle>> inRange(double lo, double hi) async => SamplePuzzles.all();
  @override
  Future<Puzzle?> byId(String id) async => null;
}

class FakeAlarms implements AlarmPort {
  final followUps = <DateTime>[];
  var cancelled = 0;
  @override
  Future<void> armFollowUp(int b, String l, DateTime at) async => followUps.add(at);
  @override
  Future<void> cancelFollowUp(int b) async => cancelled++;
  @override
  Future<void> stopRinging(int b) async {}
}

class Recorder implements AttemptRecorder {
  final attempts = <PuzzleAttempt>[];
  int completed = 0;
  @override
  void record(PuzzleAttempt a, double b, double c, String k) => attempts.add(a);
  @override
  void saveSkill(SkillEstimate s) {}
  @override
  void sessionCompleted(AlarmSession s, double seconds, String kind) => completed++;
}

WakeSessionController make(int required, FakeAlarms alarms, Recorder rec, MemorySessions store) => WakeSessionController(
      session: AlarmSession(alarmId: 1, requiredPuzzles: required, maxSnoozes: 2),
      skill: SkillEstimate(rating: 1000),
      mode: MorningDifficulty.balanced,
      puzzles: SamplePuzzleSource(),
      store: store,
      recorder: rec,
      alarms: alarms,
      advanceDelay: const Duration(milliseconds: 1),
      rng: Random(5),
    );

void main() {
  test('solving the required puzzle completes the alarm and records skill', () async {
    final alarms = FakeAlarms(), rec = Recorder(), store = MemorySessions();
    final c = make(1, alarms, rec, store);
    await c.start();
    expect(c.stage, Stage.solving);
    final p = c.currentPuzzle!;
    for (var i = 1; i < p.moves.length; i += 2) {
      await c.submitMove(p.moves[i]);
    }
    expect(c.stage, Stage.celebrating);
    expect(rec.attempts.length, 1);
    expect(rec.completed, 1);
    expect(store.loadSession(1)!.isCompleted, true);
    expect(alarms.cancelled, greaterThan(0)); // follow-up cancelled on completion
  });

  test('a wrong move does not advance', () async {
    final c = make(1, FakeAlarms(), Recorder(), MemorySessions());
    await c.start();
    await c.submitMove('a1a2');
    expect(c.stage, Stage.solving);
  });

  test('snooze arms a follow-up and keeps the session', () async {
    final alarms = FakeAlarms(), store = MemorySessions();
    final c = make(2, alarms, Recorder(), store);
    await c.start();
    expect(await c.snooze(), true);
    expect(alarms.followUps.length, greaterThanOrEqualTo(2)); // safety net + snooze
    expect(store.loadSession(1)!.snoozeCount, 1);
  });

  test('alarm id helpers round trip', () {
    expect(AlarmService.baseOf(AlarmService.slotId(7, 3)), 7);
    expect(AlarmService.baseOf(AlarmService.followUpId(7)), 7);
  });
}
