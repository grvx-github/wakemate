import 'dart:math';

enum Phase { ringing, solving, snoozed, completed }

enum SessionFailure { snoozeLimitReached, invalidTransition, alreadyCompleted }

class SessionException implements Exception {
  final SessionFailure failure;
  const SessionException(this.failure);
  @override
  String toString() => 'SessionException($failure)';
}

/// Pure, persistable state machine for "an alarm that must be earned off".
class AlarmSession {
  final int alarmId;
  final int requiredPuzzles;
  final int maxSnoozes;
  final DateTime startedAt;
  int solved;
  int snoozeCount;
  Phase phase;
  DateTime? snoozedUntil;

  AlarmSession({
    required this.alarmId,
    required int requiredPuzzles,
    this.maxSnoozes = 3,
    DateTime? startedAt,
    this.solved = 0,
    this.snoozeCount = 0,
    this.phase = Phase.ringing,
    this.snoozedUntil,
  })  : requiredPuzzles = max(1, requiredPuzzles),
        startedAt = startedAt ?? DateTime.now();

  int get remainingPuzzles => max(0, requiredPuzzles - solved);
  bool get isCompleted => phase == Phase.completed;

  /// A session older than 3 h belongs to a previous morning and must not be resumed.
  bool isFresh([DateTime? now]) => (now ?? DateTime.now()).difference(startedAt).inMinutes < 180;

  void beganSolving() {
    _guard();
    phase = Phase.solving;
  }

  void puzzleSolved() {
    _guard();
    if (phase != Phase.solving) throw const SessionException(SessionFailure.invalidTransition);
    solved++;
    if (solved >= requiredPuzzles) phase = Phase.completed;
  }

  /// Returns when the follow-up alarm should ring. Solved puzzles are kept.
  DateTime snooze(Duration d, {DateTime? now}) {
    _guard();
    if (snoozeCount >= maxSnoozes) throw const SessionException(SessionFailure.snoozeLimitReached);
    snoozeCount++;
    final until = (now ?? DateTime.now()).add(d);
    phase = Phase.snoozed;
    snoozedUntil = until;
    return until;
  }

  /// iOS/Android always let the user silence an alarm, so we re-arm 3 minutes later.
  DateTime systemStopped({DateTime? now}) {
    _guard();
    final until = (now ?? DateTime.now()).add(const Duration(minutes: 3));
    phase = Phase.snoozed;
    snoozedUntil = until;
    return until;
  }

  void snoozeElapsed() {
    _guard();
    phase = Phase.ringing;
  }

  void _guard() {
    if (phase == Phase.completed) throw const SessionException(SessionFailure.alreadyCompleted);
  }

  Map<String, dynamic> toJson() => {
        'alarmId': alarmId,
        'requiredPuzzles': requiredPuzzles,
        'maxSnoozes': maxSnoozes,
        'startedAt': startedAt.toIso8601String(),
        'solved': solved,
        'snoozeCount': snoozeCount,
        'phase': phase.name,
        'snoozedUntil': snoozedUntil?.toIso8601String(),
      };

  factory AlarmSession.fromJson(Map<String, dynamic> j) => AlarmSession(
        alarmId: j['alarmId'] as int,
        requiredPuzzles: j['requiredPuzzles'] as int,
        maxSnoozes: j['maxSnoozes'] as int,
        startedAt: DateTime.parse(j['startedAt'] as String),
        solved: j['solved'] as int,
        snoozeCount: j['snoozeCount'] as int,
        phase: Phase.values.byName(j['phase'] as String),
        snoozedUntil: j['snoozedUntil'] == null ? null : DateTime.parse(j['snoozedUntil'] as String),
      );
}
