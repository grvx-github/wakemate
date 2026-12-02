# WakeMate for Android (Flutter)

Same product as the iOS app: an alarm that asks you to solve adaptive chess puzzles to dismiss it.
Runs on an **Android emulator on Windows**, so you can actually try it.

## Features
Alarm creation/editing (time, label, repeat days, puzzle count, difficulty, snooze length/limit), exact alarms with a
full-screen ring screen, vibration and a gradual volume fade, a follow-up alarm if you silence it with puzzles unfinished,
adaptive puzzle engine (Elo/Glicko-style, per-theme skill, warm-up + ramp, morning-fatigue modes), real chess rules
(`chess` package), drag/tap board with hints, Chess.com rating lookup and daily refresh (game rating is kept separate
from puzzle rating), onboarding (Chess.com / manual / 5-puzzle assessment), streaks, XP/levels, badges, weekly summary,
consistency score, daily challenge, practice, history with solution review and theme explanations, routine timer,
optional soft background sound, board themes (incl. high contrast), settings.

## Android limits (honest)
* The `alarm` plugin has no native repeat: the app schedules the **next 7 occurrences** and tops them up whenever it opens
  or an alarm rings. If you never open the app for 7+ days the schedule runs dry.
* Android always lets the user silence an alarm from its notification. WakeMate then arms a follow-up alarm 3 minutes later;
  it cannot force you to finish.
* Some phone makers (Xiaomi, Oppo, Samsung power saving, ...) delay alarms for apps under battery optimisation. Exempt WakeMate.
* `USE_EXACT_ALARM` is only permitted by Google Play for alarm-clock apps (this is one).
* Persistence is SharedPreferences JSON, fine for one person's history, not a database.

## Setup on Windows (VS Code)
1. Install **Flutter** (VS Code: install the *Flutter* extension, then Ctrl+Shift+P -> "Flutter: New Project" offers to download the SDK)
   and **Android Studio** (for the Android SDK + emulator). Then in a terminal: `flutter doctor` and fix what it lists
   (accept licences: `flutter doctor --android-licenses`).
2. Create an emulator: Android Studio -> Device Manager -> Create device (e.g. Pixel 8, API 34+).
3. In this folder (`wakemate_flutter`), in **PowerShell**:
   ```powershell
   powershell -File scripts/setup_android.ps1     # generates android/ and patches permissions (once)
   pip install zstandard; python scripts/fetch_puzzles.py   # optional: ~1900 real puzzles (else 2 samples)
   flutter pub get
   flutter analyze
   flutter test
   flutter run                                    # with the emulator running
   ```
4. Try an alarm: Home -> **+** -> set a time 2 minutes ahead -> Save -> lock the emulator. Allow notification and
   exact-alarm permission when asked (Settings -> Apps -> WakeMate -> Alarms & reminders if needed).

## Without installing anything: CI
`.github/workflows/flutter.yml` runs analyze + tests + builds a debug **APK** on GitHub (`android-results` artifact, plus
`errors.txt`). Drag the APK onto a running emulator to install it.

## If `flutter analyze` complains about the alarm plugin
The plugin's API moves between versions. All of it is in `lib/services/alarm_service.dart`. In particular
`Alarm.ringing.listen((set) ...)` was `Alarm.ringStream.stream.listen((AlarmSettings a) ...)` in older versions
(the file has a comment showing the swap).
