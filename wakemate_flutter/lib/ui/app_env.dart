import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import '../core/alarm_session.dart';
import '../core/engine.dart';
import '../data/app_state.dart';
import '../data/puzzle.dart';
import '../services/alarm_service.dart';
import '../services/chesscom.dart';
import '../services/wake_session.dart';
import 'ring_screen.dart';

/// Composition root: services shared by every screen.
class AppEnv {
  final AppState state;
  final AlarmService alarms;
  final PuzzleSource puzzles;
  final ChessComClient chessCom;
  final navigatorKey = GlobalKey<NavigatorState>();
  final AudioPlayer _ambient = AudioPlayer();
  bool ringShowing = false;

  AppEnv({required this.state, required this.alarms, required this.puzzles, required this.chessCom});

  // ---- ambient background sound (soft brown noise, generated asset) ----
  Future<void> startAmbient() async {
    try {
      await _ambient.setReleaseMode(ReleaseMode.loop);
      await _ambient.setVolume(0.25);
      await _ambient.play(AssetSource('ambient.wav'));
    } catch (_) {}
  }

  Future<void> stopAmbient() async {
    try {
      await _ambient.stop();
    } catch (_) {}
  }

  // ---- practice / daily challenge / assessment controllers (no real alarm attached) ----
  WakeSessionController practice({required String kind, required int count, required MorningDifficulty mode}) {
    return WakeSessionController(
      session: AlarmSession(alarmId: 0, requiredPuzzles: count, maxSnoozes: 0),
      skill: (state.profile?.skill ?? SkillEstimate(rating: 800, deviation: 350)).copy(),
      mode: mode,
      kind: kind,
      puzzles: puzzles,
      store: MemorySessions(),
      recorder: state,
      alarms: _NoAlarms(),
      safetyNet: false,
    );
  }

  WakeSessionController assessment() => WakeSessionController(
        session: AlarmSession(alarmId: 0, requiredPuzzles: 5, maxSnoozes: 0),
        skill: SkillEstimate(rating: 800, deviation: 350),
        mode: MorningDifficulty.sharp,
        kind: 'assessment',
        puzzles: puzzles,
        store: MemorySessions(),
        recorder: NoopRecorder(),
        alarms: _NoAlarms(),
        safetyNet: false,
      );

  // ---- alarm ringing ----
  Future<void> checkRinging() async {
    try {
      for (final id in await alarms.currentlyRinging()) {
        await handleRing(id);
      }
    } catch (_) {}
  }

  Future<void> handleRing(int id) async {
    if (id >= AlarmService.routineId) {
      await alarms.stopId(id);
      final ctx = navigatorKey.currentContext;
      if (ctx != null && ctx.mounted) {
        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(content: Text('Routine timer done.')));
      }
      return;
    }
    final base = AlarmService.baseOf(id);
    final alarm = state.alarmById(base);
    if (alarm == null) {
      await alarms.stopRinging(base);
      return;
    }
    if (ringShowing || state.profile == null) return;

    var session = state.loadSession(alarm.id);
    if (session != null && session.isFresh() && session.isCompleted) {
      await alarms.stopRinging(base); // already done this morning
      return;
    }
    if (session == null || !session.isFresh() || session.isCompleted) {
      session = AlarmSession(alarmId: alarm.id, requiredPuzzles: alarm.puzzleCount, maxSnoozes: alarm.maxSnoozes);
      state.saveSession(session);
    }
    ringShowing = true;
    await navigatorKey.currentState?.push(MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => RingScreen(env: this, alarm: alarm, session: session!),
    ));
    ringShowing = false;
    await alarms.syncAll(state.alarms);
  }

  /// Refreshes the Chess.com GAME rating at most once a day. Silent on failure (offline is fine).
  Future<void> refreshChessCom({bool force = false}) async {
    final p = state.profile;
    final user = p?.chessComUsername;
    if (p == null || user == null) return;
    if (!force && p.lastRefresh != null && DateTime.now().difference(p.lastRefresh!).inHours < 24) return;
    try {
      final s = await chessCom.stats(user);
      final cat = RatingCategory.values.firstWhere((c) => c.name == p.category, orElse: () => RatingCategory.rapid);
      state.updateProfile((pr) {
        pr.gameRating = s.rating(cat) ?? s.ratings.values.firstOrNull;
        pr.lastRefresh = DateTime.now();
      });
    } catch (_) {}
  }
}

class _NoAlarms implements AlarmPort {
  @override
  Future<void> armFollowUp(int alarmBase, String label, DateTime at) async {}
  @override
  Future<void> cancelFollowUp(int alarmBase) async {}
  @override
  Future<void> stopRinging(int alarmBase) async {}
}

class AppScope extends InheritedWidget {
  final AppEnv env;
  const AppScope({super.key, required this.env, required super.child});
  static AppEnv of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<AppScope>()!.env;
  @override
  bool updateShouldNotify(AppScope old) => env != old.env;
}
