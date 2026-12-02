import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:wakemate/core/engine.dart';

PuzzleDescriptor puzzle(double r, [List<String> themes = const ['fork']]) =>
    PuzzleDescriptor(id: 'p$r', rating: r, themes: themes, expectedSeconds: 30);

void main() {
  const engine = AdaptiveEngine();

  test('fast clean solves raise rating gradually', () {
    var s = SkillEstimate(rating: 1000);
    for (var i = 0; i < 5; i++) {
      s = engine.updated(s, PuzzleAttempt(puzzle: puzzle(1000), solved: true, solveSeconds: 15));
    }
    expect(s.rating, greaterThan(1000));
    expect(s.rating, lessThan(1000 + 5 * 40));
  });

  test('repeated failures lower rating', () {
    var s = SkillEstimate(rating: 1200);
    for (var i = 0; i < 4; i++) {
      s = engine.updated(s, PuzzleAttempt(puzzle: puzzle(1200), solved: false, solveSeconds: 60));
    }
    expect(s.rating, lessThan(1200));
  });

  test('lucky solve of a much harder puzzle is capped', () {
    final s = SkillEstimate(rating: 1000, deviation: 350);
    final n = engine.updated(s, PuzzleAttempt(puzzle: puzzle(1800), solved: true, solveSeconds: 10));
    expect(n.rating - s.rating, lessThanOrEqualTo(40));
  });

  test('hints and mistakes reduce score but a solve still counts', () {
    final clean = engine.score(PuzzleAttempt(puzzle: puzzle(1000), solved: true, solveSeconds: 10));
    final aided = engine.score(PuzzleAttempt(puzzle: puzzle(1000), solved: true, wrongMoves: 1, hintsUsed: 1, solveSeconds: 10));
    expect(clean, greaterThan(aided));
    expect(aided, greaterThan(0));
  });

  test('theme offsets separate weak from strong while overall rating stays put', () {
    var s = SkillEstimate(rating: 1000);
    for (var i = 0; i < 8; i++) {
      s = engine.updated(s, PuzzleAttempt(puzzle: puzzle(1000, ['fork']), solved: false, solveSeconds: 60));
      s = engine.updated(s, PuzzleAttempt(puzzle: puzzle(1000, ['mateIn1']), solved: true, solveSeconds: 10));
    }
    expect(s.themeOffsets['fork']!, lessThan(0));
    expect(s.themeOffsets['mateIn1']!, greaterThan(0));
    expect((s.rating - 1000).abs(), lessThan(60));
  });

  test('warm-up first, then ramp, with step-up cap', () {
    final s = SkillEstimate(rating: 1000);
    final warm = engine.targetRating(s, index: 0, total: 5, mode: MorningDifficulty.balanced);
    expect(warm, 750);
    final next = engine.targetRating(s, index: 1, total: 5, mode: MorningDifficulty.sharp, previousPuzzleRating: 750);
    expect(next, lessThanOrEqualTo(750 + 120));
  });

  test('selection stays near the target', () {
    final pool = [for (var r = 600.0; r <= 1800; r += 25) puzzle(r)];
    final s = SkillEstimate(rating: 1000);
    final rng = Random(1);
    for (var i = 0; i < 50; i++) {
      final p = engine.nextPuzzle(pool, s, 950, rng: rng)!;
      expect((p.rating - 950).abs(), lessThan(300));
    }
  });

  test('uncertainty grows while inactive', () {
    final s = SkillEstimate(rating: 1000, deviation: 80);
    expect(engine.decayed(s, 30).deviation, greaterThan(80));
  });

  test('skill JSON round trip', () {
    final s = SkillEstimate(rating: 1100, deviation: 120, themeOffsets: {'fork': -20.5}, themeAttempts: {'fork': 3});
    final b = SkillEstimate.fromJson(s.toJson());
    expect(b.rating, 1100);
    expect(b.themeOffsets['fork'], -20.5);
    expect(b.themeAttempts['fork'], 3);
  });
}
