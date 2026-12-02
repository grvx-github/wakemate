import 'dart:async';
import 'package:alarm/alarm.dart';
import 'package:permission_handler/permission_handler.dart';
import '../core/gamification.dart';
import '../data/models.dart';

/// What the session controller needs from the alarm layer (faked in tests).
abstract class AlarmPort {
  Future<void> stopRinging(int alarmBase);
  Future<void> armFollowUp(int alarmBase, String label, DateTime at);
  Future<void> cancelFollowUp(int alarmBase);
}

/// Android alarm layer on top of the `alarm` plugin (exact alarms, full-screen intent, volume fade).
///
/// ANDROID REALITIES: the plugin has no native repeat, so we schedule the next 7 occurrences
/// of each alarm and re-sync whenever the app opens or an alarm rings. If the app isn't opened
/// for over a week the schedule runs dry. Users can always silence an alarm from the
/// notification, so unfinished puzzles re-arm a follow-up alarm 3 minutes later.
class AlarmService implements AlarmPort {
  static const slotsPerAlarm = 7;
  static const followUpBase = 1000000000;
  static const routineId = 2000000000;

  static int slotId(int base, int n) => base * 100 + n;
  static int followUpId(int base) => followUpBase + base;
  static int baseOf(int id) => id >= followUpBase ? id - followUpBase : id ~/ 100;

  Future<void> _chain = Future.value();
  StreamSubscription<dynamic>? _sub;

  /// The plugin warns that concurrent set/stop calls can crash, so everything is serialised.
  Future<T> _serial<T>(Future<T> Function() f) {
    final c = Completer<T>();
    _chain = _chain.then((_) async {
      try {
        c.complete(await f());
      } catch (e, s) {
        c.completeError(e, s);
      }
    });
    return c.future;
  }

  Future<void> init() => Alarm.init();

  Future<bool> requestPermissions() async {
    final n = await Permission.notification.request();
    final e = await Permission.scheduleExactAlarm.request();
    return n.isGranted && (e.isGranted || e.isLimited);
  }

  /// Calls [onRing] with the id of every alarm that starts ringing.
  /// If the analyzer rejects `Alarm.ringing`, your plugin version uses the older
  /// `Alarm.ringStream.stream.listen((AlarmSettings a) => onRing(a.id))` instead.
  void listen(void Function(int id) onRing) {
    _sub?.cancel();
    _sub = Alarm.ringing.listen((set) {
      for (final a in set.alarms) {
        onRing(a.id);
      }
    });
  }

  /// Cold start via the full-screen intent can miss the stream event, so ask directly.
  Future<List<int>> currentlyRinging() async {
    final out = <int>[];
    for (final a in await Alarm.getAlarms()) {
      if (await Alarm.isRinging(a.id)) out.add(a.id);
    }
    return out;
  }

  AlarmSettings _settings(int id, DateTime at, String title, String body) => AlarmSettings(
        id: id,
        dateTime: at,
        assetAudioPath: 'assets/alarm.wav',
        loopAudio: true,
        vibrate: true,
        warningNotificationOnKill: true,
        androidFullScreenIntent: true,
        // Gradual intensity: volume fades in over 10 s.
        volumeSettings: VolumeSettings.fade(
          volume: 0.8,
          fadeDuration: const Duration(seconds: 10),
          volumeEnforced: true,
        ),
        notificationSettings: NotificationSettings(title: title, body: body, stopButton: 'Stop'),
      );

  Future<void> _stopIfNotRinging(int id) async {
    if (!await Alarm.isRinging(id)) await Alarm.stop(id);
  }

  /// Re-registers every alarm. Occurrences that are ringing right now are left alone.
  Future<void> syncAll(List<AlarmModel> alarms) => _serial(() async {
        final now = DateTime.now();
        for (final a in alarms) {
          final times = NextAlarm.upcoming(AlarmSpec.of(a), now, count: slotsPerAlarm);
          for (var n = 0; n < slotsPerAlarm; n++) {
            final id = slotId(a.id, n);
            if (n < times.length) {
              await Alarm.set(
                  alarmSettings: _settings(id, times[n], a.label.isEmpty ? 'Time to wake up' : a.label,
                      'Solve your chess puzzles to dismiss.'));
            } else {
              await _stopIfNotRinging(id);
            }
          }
        }
      });

  Future<void> removeAlarm(int base) => _serial(() async {
        for (var n = 0; n < slotsPerAlarm; n++) {
          await Alarm.stop(slotId(base, n));
        }
        await Alarm.stop(followUpId(base));
      });

  @override
  Future<void> stopRinging(int base) => _serial(() async {
        for (var n = 0; n < slotsPerAlarm; n++) {
          await _stopIfNotRinging(slotId(base, n)); // never cancels a *future* occurrence
        }
        await _stopIfNotRinging(followUpId(base));
      });

  @override
  Future<void> armFollowUp(int base, String label, DateTime at) => _serial(() async {
        await Alarm.set(
            alarmSettings: _settings(followUpId(base), at, label.isEmpty ? 'Finish your puzzles' : label,
                'Your puzzles are still waiting.'));
      });

  @override
  Future<void> cancelFollowUp(int base) => _serial(() => Alarm.stop(followUpId(base)));

  Future<void> scheduleRoutine(DateTime at) => _serial(() async {
        await Alarm.set(alarmSettings: _settings(routineId, at, 'Routine timer done', 'Time is up.'));
      });

  Future<void> stopId(int id) => _serial(() => Alarm.stop(id));

  void dispose() => _sub?.cancel();
}
