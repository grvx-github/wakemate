import 'dart:math';
import 'package:flutter/foundation.dart';
import '../core/alarm_session.dart';
import '../core/chess_position.dart';
import '../core/engine.dart';
import '../core/puzzle_session.dart';
import '../data/puzzle.dart';
import 'alarm_service.dart';

abstract class SessionStorage {
  AlarmSession? loadSession(int alarmId);
  void saveSession(AlarmSession s);
}

abstract class AttemptRecorder {
  void record(PuzzleAttempt a, double ratingBefore, double ratingAfter, String kind);
  void saveSkill(SkillEstimate s);
  void sessionCompleted(AlarmSession s, double seconds, String kind);
}

class NoopRecorder implements AttemptRecorder {
  @override
  void record(PuzzleAttempt a, double b, double c, String k) {}
  @override
  void saveSkill(SkillEstimate s) {}
  @override
  void sessionCompleted(AlarmSession s, double seconds, String kind) {}
}

class MemorySessions implements SessionStorage {
  final _m = <int, AlarmSession>{};
  @override
  AlarmSession? loadSession(int id) => _m[id];
  @override
  void saveSession(AlarmSession s) => _m[s.alarmId] = s;
}

enum Stage { loading, solving, celebrating, failed }

/// Drives one wake-up: pick puzzle -> validate moves -> update skill -> advance the AlarmSession.
class WakeSessionController extends ChangeNotifier {
  Stage stage = Stage.loading;
  AlarmSession session;
  SkillEstimate skill;
  String fen = '';
  bool sideToMoveIsWhite = true;
  String? message;
  String? hintSquare;
  String? failure;
  Puzzle? currentPuzzle;
  int wrongMovesThisPuzzle = 0;

  final MorningDifficulty mode;
  final String kind; // alarm | daily | practice | assessment
  final String label;
  final Duration snoozeFor;
  final Duration advanceDelay;
  final bool safetyNet;
  final PuzzleSource puzzles;
  final SessionStorage store;
  final AttemptRecorder recorder;
  final AlarmPort alarms;
  final AdaptiveEngine engine;
  final Random rng;

  PuzzleSession? _ps;
  DateTime _startedAt = DateTime.now();
  DateTime _sessionStartedAt = DateTime.now();
  bool _hasStarted = false;
  final _seen = <String>{};
  double? _lastRating;

  static const _cheers = ['Nice one.', 'Sharp.', 'Clean.', "That's the move.", 'Good eye.', 'Well found.'];

  /// [safetyNet]: real alarms only. While puzzles are being solved a follow-up alarm stays armed,
  /// so falling back asleep mid-session re-rings instead of silently ending.
  WakeSessionController({
    required this.session,
    required this.skill,
    required this.mode,
    required this.puzzles,
    required this.store,
    required this.recorder,
    required this.alarms,
    this.kind = 'alarm',
    this.label = '',
    this.snoozeFor = const Duration(minutes: 5),
    this.advanceDelay = const Duration(milliseconds: 900),
    this.safetyNet = true,
    this.engine = const AdaptiveEngine(),
    Random? rng,
  }) : rng = rng ?? Random();

  bool get canSkip => stage == Stage.solving && wrongMovesThisPuzzle >= 2;

  Future<void> start() async {
    if (_hasStarted) return;
    _hasStarted = true;
    final saved = store.loadSession(session.alarmId);
    if (saved != null && !saved.isCompleted) session = saved; // resume after relaunch
    _sessionStartedAt = DateTime.now();
    session.beganSolving();
    store.saveSession(session);
    if (safetyNet) {
      await alarms.stopRinging(session.alarmId); // quiet while the user is actively solving
      await _armSafetyNet();
    }
    await _loadNext();
  }

  Future<void> submitMove(String uci) async {
    final ps = _ps;
    if (stage != Stage.solving || ps == null) return;
    final v = ps.submit(uci);
    hintSquare = null;
    switch (v.kind) {
      case VerdictKind.illegal: // a bad drag is not a mistake
        message = null;
        notifyListeners();
      case VerdictKind.incorrect:
        wrongMovesThisPuzzle = ps.wrongMoves;
        message = 'Not quite. Look again.';
        notifyListeners();
      case VerdictKind.correct:
        fen = ps.position.fen;
        message = null;
        notifyListeners();
      case VerdictKind.solved:
        fen = ps.position.fen;
        notifyListeners();
        await _finish(solved: true);
    }
  }

  void hint() {
    final ps = _ps;
    if (stage != Stage.solving || ps == null) return;
    hintSquare = ps.hint();
    notifyListeners();
  }

  /// Skipping counts as a miss for skill purposes but NOT toward the alarm.
  Future<void> skip() async {
    if (canSkip) await _finish(solved: false);
  }

  Future<void> retry() => _loadNext();

  /// Returns true if accepted (caller should close the puzzle UI).
  Future<bool> snooze() async {
    try {
      final until = session.snooze(snoozeFor);
      store.saveSession(session);
      await alarms.cancelFollowUp(session.alarmId);
      await alarms.armFollowUp(session.alarmId, label, until);
      return true;
    } on SessionException {
      message = "No snoozes left. You've got this.";
      notifyListeners();
      return false;
    }
  }

  Future<void> _armSafetyNet() async {
    if (!safetyNet) return;
    await alarms.cancelFollowUp(session.alarmId);
    await alarms.armFollowUp(session.alarmId, label, DateTime.now().add(const Duration(minutes: 5)));
  }

  Future<void> _loadNext() async {
    if (session.isCompleted) {
      stage = Stage.celebrating;
      notifyListeners();
      return;
    }
    stage = Stage.loading;
    notifyListeners();
    final target = engine.targetRating(skill,
        index: session.solved, total: session.requiredPuzzles, mode: mode, previousPuzzleRating: _lastRating);
    try {
      final pool = await puzzles.inRange(target - 300, target + 300);
      final descriptors = pool.map((p) => p.descriptor).toList();
      final pick = engine.nextPuzzle(descriptors, skill, target, recentIds: _seen, rng: rng) ??
          engine.nextPuzzle(descriptors, skill, target, recentIds: const {}, rng: rng);
      final puzzle = pick == null ? null : pool.firstWhere((p) => p.id == pick.id);
      final start = puzzle == null ? null : ChessPosition.fromFen(puzzle.fen);
      if (puzzle == null || start == null) {
        failure = 'No puzzles available. Check your puzzle pack and try again.';
        stage = Stage.failed;
        notifyListeners();
        return;
      }
      final ps = PuzzleSession(start, puzzle.moves);
      _ps = ps;
      currentPuzzle = puzzle;
      _seen.add(puzzle.id);
      _lastRating = puzzle.rating;
      fen = ps.position.fen;
      final parts = fen.split(' ');
      sideToMoveIsWhite = parts.length > 1 && parts[1] == 'w';
      wrongMovesThisPuzzle = 0;
      hintSquare = null;
      _startedAt = DateTime.now();
      stage = Stage.solving;
    } catch (_) {
      failure = "Couldn't load puzzles.";
      stage = Stage.failed;
    }
    notifyListeners();
  }

  Future<void> _finish({required bool solved}) async {
    final puzzle = currentPuzzle;
    final ps = _ps;
    if (puzzle == null || ps == null) return;
    final attempt = PuzzleAttempt(
      puzzle: puzzle.descriptor,
      solved: solved,
      wrongMoves: ps.wrongMoves,
      hintsUsed: ps.hintsUsed,
      solveSeconds: DateTime.now().difference(_startedAt).inMilliseconds / 1000.0,
    );
    final before = skill.rating;
    skill = engine.updated(skill, attempt);
    recorder.record(attempt, before, skill.rating, kind);
    recorder.saveSkill(skill);

    if (solved) {
      session.puzzleSolved();
      store.saveSession(session);
      message = _cheers[session.solved % _cheers.length];
      if (session.isCompleted) {
        recorder.sessionCompleted(
            session, DateTime.now().difference(_sessionStartedAt).inMilliseconds / 1000.0, kind);
        if (safetyNet) await alarms.cancelFollowUp(session.alarmId);
        stage = Stage.celebrating;
        notifyListeners();
        return;
      }
      await _armSafetyNet();
      notifyListeners();
      await Future<void>.delayed(advanceDelay);
    }
    await _loadNext();
  }
}
