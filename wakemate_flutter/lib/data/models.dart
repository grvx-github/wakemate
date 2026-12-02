import '../core/engine.dart';

class AlarmModel {
  int id; // small stable int; the alarm plugin ids are derived from it
  String label;
  int hour;
  int minute;
  List<int> weekdays; // 1 = Sunday ... 7 = Saturday; empty = one-time
  bool enabled;
  int snoozeMinutes;
  int maxSnoozes;
  int puzzleCount;
  MorningDifficulty difficulty;

  AlarmModel({
    required this.id,
    this.label = '',
    this.hour = 7,
    this.minute = 0,
    List<int>? weekdays,
    this.enabled = true,
    this.snoozeMinutes = 5,
    this.maxSnoozes = 3,
    this.puzzleCount = 3,
    this.difficulty = MorningDifficulty.balanced,
  }) : weekdays = weekdays ?? [2, 3, 4, 5, 6];

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'hour': hour,
        'minute': minute,
        'weekdays': weekdays,
        'enabled': enabled,
        'snoozeMinutes': snoozeMinutes,
        'maxSnoozes': maxSnoozes,
        'puzzleCount': puzzleCount,
        'difficulty': difficulty.name,
      };

  factory AlarmModel.fromJson(Map<String, dynamic> j) => AlarmModel(
        id: j['id'] as int,
        label: j['label'] as String? ?? '',
        hour: j['hour'] as int,
        minute: j['minute'] as int,
        weekdays: ((j['weekdays'] as List?) ?? []).cast<int>(),
        enabled: j['enabled'] as bool? ?? true,
        snoozeMinutes: j['snoozeMinutes'] as int? ?? 5,
        maxSnoozes: j['maxSnoozes'] as int? ?? 3,
        puzzleCount: j['puzzleCount'] as int? ?? 3,
        difficulty: MorningDifficulty.values.byName(j['difficulty'] as String? ?? 'balanced'),
      );
}

class AttemptRecord {
  final String puzzleId;
  final DateTime date;
  final bool solved;
  final int wrongMoves;
  final int hintsUsed;
  final double seconds;
  final double puzzleRating;
  final List<String> themes;
  final double ratingBefore;
  final double ratingAfter;
  final String kind;

  const AttemptRecord({
    required this.puzzleId,
    required this.date,
    required this.solved,
    required this.wrongMoves,
    required this.hintsUsed,
    required this.seconds,
    required this.puzzleRating,
    required this.themes,
    required this.ratingBefore,
    required this.ratingAfter,
    this.kind = 'alarm',
  });

  bool get isClean => solved && wrongMoves == 0 && hintsUsed == 0;

  Map<String, dynamic> toJson() => {
        'puzzleId': puzzleId,
        'date': date.toIso8601String(),
        'solved': solved,
        'wrongMoves': wrongMoves,
        'hintsUsed': hintsUsed,
        'seconds': seconds,
        'puzzleRating': puzzleRating,
        'themes': themes,
        'ratingBefore': ratingBefore,
        'ratingAfter': ratingAfter,
        'kind': kind,
      };

  factory AttemptRecord.fromJson(Map<String, dynamic> j) => AttemptRecord(
        puzzleId: j['puzzleId'] as String,
        date: DateTime.parse(j['date'] as String),
        solved: j['solved'] as bool,
        wrongMoves: j['wrongMoves'] as int,
        hintsUsed: j['hintsUsed'] as int,
        seconds: (j['seconds'] as num).toDouble(),
        puzzleRating: (j['puzzleRating'] as num).toDouble(),
        themes: (j['themes'] as List).cast<String>(),
        ratingBefore: (j['ratingBefore'] as num).toDouble(),
        ratingAfter: (j['ratingAfter'] as num).toDouble(),
        kind: j['kind'] as String? ?? 'alarm',
      );
}

class CompletionRecord {
  final DateTime date;
  final String kind; // alarm | daily | practice
  final int puzzles;
  final int snoozes;
  final double seconds;
  const CompletionRecord({
    required this.date,
    required this.kind,
    required this.puzzles,
    required this.snoozes,
    required this.seconds,
  });

  Map<String, dynamic> toJson() => {
        'date': date.toIso8601String(),
        'kind': kind,
        'puzzles': puzzles,
        'snoozes': snoozes,
        'seconds': seconds,
      };

  factory CompletionRecord.fromJson(Map<String, dynamic> j) => CompletionRecord(
        date: DateTime.parse(j['date'] as String),
        kind: j['kind'] as String,
        puzzles: j['puzzles'] as int,
        snoozes: j['snoozes'] as int,
        seconds: (j['seconds'] as num).toDouble(),
      );
}

class Profile {
  SkillEstimate skill;
  String? chessComUsername;
  String? category; // rapid | blitz | bullet
  int? gameRating; // Chess.com GAME rating, display only
  DateTime? lastRefresh;
  Profile({required this.skill, this.chessComUsername, this.category, this.gameRating, this.lastRefresh});

  Map<String, dynamic> toJson() => {
        'skill': skill.toJson(),
        'chessComUsername': chessComUsername,
        'category': category,
        'gameRating': gameRating,
        'lastRefresh': lastRefresh?.toIso8601String(),
      };

  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
        skill: SkillEstimate.fromJson(j['skill'] as Map<String, dynamic>),
        chessComUsername: j['chessComUsername'] as String?,
        category: j['category'] as String?,
        gameRating: j['gameRating'] as int?,
        lastRefresh: j['lastRefresh'] == null ? null : DateTime.parse(j['lastRefresh'] as String),
      );
}
