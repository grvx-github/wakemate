import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/alarm_session.dart';
import '../core/engine.dart';
import '../services/wake_session.dart';
import 'models.dart';

/// All persisted state (SharedPreferences, JSON) plus settings. Implements the storage /
/// recording interfaces the session controller needs.
class AppState extends ChangeNotifier implements SessionStorage, AttemptRecorder {
  late SharedPreferences _p;

  List<AlarmModel> alarms = [];
  List<AttemptRecord> attempts = [];
  List<CompletionRecord> completions = [];
  Profile? profile;

  String boardTheme = 'sunrise'; // sunrise | midnight | highContrast
  bool ambient = false;
  bool haptics = true;
  int routineMinutes = 0;
  int dailyGoal = 3;

  Future<void> load([SharedPreferences? prefs]) async {
    _p = prefs ?? await SharedPreferences.getInstance();
    List<T> list<T>(String key, T Function(Map<String, dynamic>) f) {
      final s = _p.getString(key);
      if (s == null) return [];
      try {
        return (jsonDecode(s) as List).map((e) => f(e as Map<String, dynamic>)).toList();
      } catch (_) {
        return [];
      }
    }

    alarms = list('alarms', AlarmModel.fromJson);
    attempts = list('attempts', AttemptRecord.fromJson);
    completions = list('completions', CompletionRecord.fromJson);
    final ps = _p.getString('profile');
    if (ps != null) {
      try {
        profile = Profile.fromJson(jsonDecode(ps) as Map<String, dynamic>);
      } catch (_) {}
    }
    boardTheme = _p.getString('boardTheme') ?? 'sunrise';
    ambient = _p.getBool('ambient') ?? false;
    haptics = _p.getBool('haptics') ?? true;
    routineMinutes = _p.getInt('routineMinutes') ?? 0;
    dailyGoal = _p.getInt('dailyGoal') ?? 3;
  }

  Future<void> _save(String key, Object value) => _p.setString(key, jsonEncode(value));
  void _saveAlarms() => _save('alarms', alarms.map((a) => a.toJson()).toList());
  void _saveAttempts() => _save('attempts', attempts.map((a) => a.toJson()).toList());
  void _saveCompletions() => _save('completions', completions.map((a) => a.toJson()).toList());
  void _saveProfile() {
    if (profile != null) _save('profile', profile!.toJson());
  }

  // ---- alarms ----
  AlarmModel? alarmById(int id) {
    for (final a in alarms) {
      if (a.id == id) return a;
    }
    return null;
  }

  int nextAlarmId() => alarms.isEmpty ? 1 : alarms.map((a) => a.id).reduce((a, b) => a > b ? a : b) + 1;

  void upsertAlarm(AlarmModel a) {
    final i = alarms.indexWhere((x) => x.id == a.id);
    if (i >= 0) {
      alarms[i] = a;
    } else {
      alarms.add(a);
    }
    alarms.sort((a, b) => (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute));
    _saveAlarms();
    notifyListeners();
  }

  void deleteAlarm(int id) {
    alarms.removeWhere((a) => a.id == id);
    _saveAlarms();
    notifyListeners();
  }

  // ---- profile / settings ----
  void setProfile(Profile p) {
    profile = p;
    _saveProfile();
    notifyListeners();
  }

  void updateProfile(void Function(Profile p) f) {
    if (profile == null) return;
    f(profile!);
    _saveProfile();
    notifyListeners();
  }

  void setSettings({String? boardTheme, bool? ambient, bool? haptics, int? routineMinutes, int? dailyGoal}) {
    if (boardTheme != null) {
      this.boardTheme = boardTheme;
      _p.setString('boardTheme', boardTheme);
    }
    if (ambient != null) {
      this.ambient = ambient;
      _p.setBool('ambient', ambient);
    }
    if (haptics != null) {
      this.haptics = haptics;
      _p.setBool('haptics', haptics);
    }
    if (routineMinutes != null) {
      this.routineMinutes = routineMinutes;
      _p.setInt('routineMinutes', routineMinutes);
    }
    if (dailyGoal != null) {
      this.dailyGoal = dailyGoal;
      _p.setInt('dailyGoal', dailyGoal);
    }
    notifyListeners();
  }

  Future<void> resetAll() async {
    final keys = _p.getKeys().toList();
    for (final k in keys) {
      await _p.remove(k);
    }
    alarms = [];
    attempts = [];
    completions = [];
    profile = null;
    boardTheme = 'sunrise';
    ambient = false;
    haptics = true;
    routineMinutes = 0;
    dailyGoal = 3;
    notifyListeners();
  }

  // ---- sessions ----
  @override
  AlarmSession? loadSession(int alarmId) {
    final s = _p.getString('session.$alarmId');
    if (s == null) return null;
    try {
      return AlarmSession.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  @override
  void saveSession(AlarmSession s) => _p.setString('session.${s.alarmId}', jsonEncode(s.toJson()));

  // ---- recording ----
  @override
  void record(PuzzleAttempt a, double ratingBefore, double ratingAfter, String kind) {
    attempts.add(AttemptRecord(
      puzzleId: a.puzzle.id,
      date: DateTime.now(),
      solved: a.solved,
      wrongMoves: a.wrongMoves,
      hintsUsed: a.hintsUsed,
      seconds: a.solveSeconds,
      puzzleRating: a.puzzle.rating,
      themes: a.puzzle.themes,
      ratingBefore: ratingBefore,
      ratingAfter: ratingAfter,
      kind: kind,
    ));
    _saveAttempts();
    notifyListeners();
  }

  @override
  void saveSkill(SkillEstimate s) {
    if (profile == null) return;
    profile!.skill = s;
    _saveProfile();
    notifyListeners();
  }

  @override
  void sessionCompleted(AlarmSession s, double seconds, String kind) {
    completions.add(CompletionRecord(
        date: DateTime.now(), kind: kind, puzzles: s.requiredPuzzles, snoozes: s.snoozeCount, seconds: seconds));
    _saveCompletions();
    notifyListeners();
  }

  // ---- convenience ----
  int get solvedToday {
    final n = DateTime.now();
    return attempts
        .where((a) => a.solved && a.date.year == n.year && a.date.month == n.month && a.date.day == n.day)
        .length;
  }
}
