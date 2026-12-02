import 'dart:math';

enum MorningDifficulty {
  gentle,
  balanced,
  sharp;

  /// Target offset (rating points) relative to the user's rating after the warm-up.
  double get baseOffset => switch (this) {
        MorningDifficulty.gentle => -150.0,
        MorningDifficulty.balanced => -50.0,
        MorningDifficulty.sharp => 50.0,
      };

  /// Extra offset reached by the final puzzle of the session.
  double get rampOffset => switch (this) {
        MorningDifficulty.gentle => 60.0,
        MorningDifficulty.balanced => 100.0,
        MorningDifficulty.sharp => 150.0,
      };

  String get label => '${name[0].toUpperCase()}${name.substring(1)}';
}

class SkillEstimate {
  double rating;
  double deviation; // Glicko-style uncertainty: high = we know little, so we move faster
  Map<String, double> themeOffsets; // negative = weaker at that theme
  Map<String, int> themeAttempts;

  SkillEstimate({
    required this.rating,
    this.deviation = 200,
    Map<String, double>? themeOffsets,
    Map<String, int>? themeAttempts,
  })  : themeOffsets = themeOffsets ?? {},
        themeAttempts = themeAttempts ?? {};

  SkillEstimate copy() => SkillEstimate(
        rating: rating,
        deviation: deviation,
        themeOffsets: Map.of(themeOffsets),
        themeAttempts: Map.of(themeAttempts),
      );

  Map<String, dynamic> toJson() => {
        'rating': rating,
        'deviation': deviation,
        'themeOffsets': themeOffsets,
        'themeAttempts': themeAttempts,
      };

  factory SkillEstimate.fromJson(Map<String, dynamic> j) => SkillEstimate(
        rating: (j['rating'] as num).toDouble(),
        deviation: (j['deviation'] as num?)?.toDouble() ?? 200,
        themeOffsets: ((j['themeOffsets'] as Map?) ?? {})
            .map((k, v) => MapEntry(k as String, (v as num).toDouble())),
        themeAttempts: ((j['themeAttempts'] as Map?) ?? {})
            .map((k, v) => MapEntry(k as String, (v as num).toInt())),
      );
}

class PuzzleDescriptor {
  final String id;
  final double rating;
  final List<String> themes;
  final double expectedSeconds;
  const PuzzleDescriptor({
    required this.id,
    required this.rating,
    required this.themes,
    this.expectedSeconds = 30,
  });
}

class PuzzleAttempt {
  final PuzzleDescriptor puzzle;
  final bool solved;
  final int wrongMoves;
  final int hintsUsed;
  final double solveSeconds;
  const PuzzleAttempt({
    required this.puzzle,
    required this.solved,
    this.wrongMoves = 0,
    this.hintsUsed = 0,
    required this.solveSeconds,
  });
}

class AdaptiveConfig {
  final double minRating;
  final double maxRating;
  final double minDeviation;
  final double maxDeviation;
  final double maxDeltaPerPuzzle; // hard cap on rating movement per puzzle
  final double maxStepUp; // max rise in puzzle rating between consecutive puzzles
  final double floorBelowRating;
  final double ceilingAboveRating;
  final double warmupOffset;
  final double targetSigma;
  const AdaptiveConfig({
    this.minRating = 400,
    this.maxRating = 2800,
    this.minDeviation = 60,
    this.maxDeviation = 350,
    this.maxDeltaPerPuzzle = 40,
    this.maxStepUp = 120,
    this.floorBelowRating = 300,
    this.ceilingAboveRating = 150,
    this.warmupOffset = -250,
    this.targetSigma = 60,
  });
}

/// Elo/Glicko-inspired estimator with per-theme offsets. See ARCHITECTURE.md (iOS repo) section 4.
class AdaptiveEngine {
  final AdaptiveConfig config;
  const AdaptiveEngine([this.config = const AdaptiveConfig()]);

  double expectedScore(double userRating, double puzzleRating) =>
      1.0 / (1.0 + pow(10.0, (puzzleRating - userRating) / 400.0));

  /// Converts an attempt into a score in [0,1]. Unaided, clean, on-pace = 1.
  double score(PuzzleAttempt a) {
    if (!a.solved) return 0;
    var s = 1.0;
    s -= min(0.5, a.wrongMoves * 0.2);
    s -= min(0.4, a.hintsUsed * 0.25);
    final ratio = a.solveSeconds / max(a.puzzle.expectedSeconds, 5);
    if (ratio > 2) s -= min(0.2, (ratio - 2) * 0.1); // slow, but never punished harshly
    return max(0.1, s); // a solve always counts for something
  }

  double kFactor(double deviation) {
    final t = (deviation - config.minDeviation) / (config.maxDeviation - config.minDeviation);
    return 12 + 36 * t.clamp(0.0, 1.0); // 12 (confident) ... 48 (new user)
  }

  SkillEstimate updated(SkillEstimate skill, PuzzleAttempt a) {
    final n = skill.copy();
    final s = score(a);
    final k = kFactor(skill.deviation);

    // Additive model: expected = overall rating + average theme effect. Overall rating and
    // theme offsets learn from the same residual, so a weak theme goes negative while the
    // overall rating stays put.
    final offs = a.puzzle.themes.map((t) => skill.themeOffsets[t] ?? 0.0).toList();
    final themeEffect = offs.isEmpty ? 0.0 : offs.reduce((x, y) => x + y) / offs.length;
    final e = expectedScore(skill.rating + themeEffect, a.puzzle.rating);
    final residual = s - e;

    var delta = k * residual;
    // One lucky solve of a much harder puzzle is weak evidence.
    if (a.puzzle.rating - skill.rating > 300 && delta > 0) delta *= 0.5;
    delta = delta.clamp(-config.maxDeltaPerPuzzle, config.maxDeltaPerPuzzle).toDouble();

    n.rating = (skill.rating + delta).clamp(config.minRating, config.maxRating).toDouble();
    n.deviation = max(config.minDeviation, skill.deviation * 0.97);

    final themeStep = (0.5 * k * residual).clamp(-20.0, 20.0).toDouble();
    for (final theme in a.puzzle.themes) {
      final off = skill.themeOffsets[theme] ?? 0.0;
      n.themeOffsets[theme] = (off * 0.98 + themeStep).clamp(-200.0, 200.0).toDouble();
      n.themeAttempts[theme] = (n.themeAttempts[theme] ?? 0) + 1;
    }
    return n;
  }

  /// Uncertainty grows while the user is away, so returning users re-calibrate quickly.
  SkillEstimate decayed(SkillEstimate skill, int inactiveDays) {
    final n = skill.copy();
    n.deviation = min(config.maxDeviation,
        sqrt(skill.deviation * skill.deviation + max(0, inactiveDays) * 25));
    return n;
  }

  /// Difficulty target for puzzle [index] (0-based) of [total] in a session.
  double targetRating(SkillEstimate skill,
      {required int index,
      required int total,
      required MorningDifficulty mode,
      double? previousPuzzleRating}) {
    double target;
    if (index == 0) {
      target = skill.rating + config.warmupOffset;
    } else {
      final progress = total > 2 ? (index - 1) / (total - 2) : 1.0;
      target = skill.rating + mode.baseOffset + mode.rampOffset * progress.clamp(0.0, 1.0);
    }
    target = min(target, skill.rating + config.ceilingAboveRating);
    target = max(target, skill.rating - config.floorBelowRating);
    if (previousPuzzleRating != null) target = min(target, previousPuzzleRating + config.maxStepUp);
    return target;
  }

  PuzzleDescriptor? nextPuzzle(List<PuzzleDescriptor> candidates, SkillEstimate skill, double target,
      {Set<String> recentIds = const {}, required Random rng}) {
    final pool = candidates.where((p) => !recentIds.contains(p.id)).toList();
    if (pool.isEmpty) return null;
    final weights = <double>[];
    for (final p in pool) {
      final z = (p.rating - target) / config.targetSigma;
      final offs = p.themes.where(skill.themeOffsets.containsKey).map((t) => skill.themeOffsets[t]!).toList();
      final mean = offs.isEmpty ? 0.0 : offs.reduce((a, b) => a + b) / offs.length;
      final themeWeight = exp(-mean / 150).clamp(0.5, 1.6); // weaker themes appear more often
      weights.add(exp(-0.5 * z * z) * themeWeight);
    }
    final total = weights.fold<double>(0, (a, b) => a + b);
    if (total <= 1e-9) {
      pool.sort((a, b) => (a.rating - target).abs().compareTo((b.rating - target).abs()));
      return pool.first;
    }
    var r = rng.nextDouble() * total;
    for (var i = 0; i < pool.length; i++) {
      r -= weights[i];
      if (r <= 0) return pool[i];
    }
    return pool.last;
  }
}
