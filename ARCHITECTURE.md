# WakeMate: Architecture (Phase 1: engine, alarm core, puzzle validation)

## 1. Layers
UI (SwiftUI Views) -> ViewModels (@Observable, MVVM) -> Services (protocols) -> Core (pure Swift)
- **Core/Puzzle**: `AdaptiveEngine`, no UI, no I/O, fully unit tested.
- **Core/Chess**: `PuzzleSession` + `ChessPosition` protocol. Real rules come from a library adapter (ChessKit via SPM).
- **Core/Alarm**: `AlarmSession` (pure state machine), `AlarmScheduling` (AlarmKit on iOS 26+, notification chain below).
- **Intents**: App Intents for the system alarm buttons.
- Phase 2: SwiftData models, services (Chess.com, puzzle providers), ViewModels, design system, screens.

## 2. Directory structure (target)
```
WakeMate/
  App/            WakeMateApp.swift, DI container
  Core/Puzzle/    AdaptiveEngine.swift                      (done)
  Core/Chess/     PuzzleSession.swift (done), ChessKitPosition.swift (phase 2)
  Core/Alarm/     AlarmSession.swift, AlarmScheduling.swift (done)
  Intents/        AlarmIntents.swift                        (done)
  Data/           SwiftData models, PuzzleProvider protocol, LichessCSVProvider, BundledProvider
  Services/       ChessComClient, RatingRefresher, SoundPlayer
  Features/       Onboarding, Home, AlarmEditor, Ringing, Puzzle, Celebration, Progress, History, Settings
  DesignSystem/   Colors, Typography, Components (Card, PrimaryButton, StreakRing, BoardView)
  Resources/      puzzles_sample.csv, sounds
WakeMateTests/    (done: engine, puzzle session, alarm session)
```

## 3. Data models (SwiftData, phase 2)
- `Alarm`: id, label, time, weekdays, enabled, snoozeSeconds, puzzleCount, morningDifficulty, soundName
- `PuzzleRecord`: id, fen, moves, rating, themes, nbMoves, expectedSeconds, source, license
- `AttemptRecord`: puzzleID, date, solved, wrongMoves, hints, seconds, ratingBefore/After
- `SkillSnapshot`: rating, deviation, themeOffsets; plus `Streak`, `XPLedger`, `Badge`

## 4. Adaptive algorithm
- **Estimator**: Elo logistic expectation with a Glicko-style uncertainty (RD). K scales 12 to 48 with RD, so new users calibrate fast and veterans move slowly.
- **Score** (not just pass/fail): clean and on pace = 1.0; -0.2 per wrong move (max -0.5); -0.25 per hint (max -0.4); slow (>2x expected) up to -0.2; any solve >= 0.1; failure = 0.
- **Guards**: +/-40 max rating change per puzzle; solving a puzzle >300 above rating halves the gain (lucky-solve protection); RD floors at 60; ratings clamp to 400-2800.
- **Inactivity**: RD grows with days away, so returning users re-calibrate quickly.
- **Theme skill**: additive model. Expected performance = overall rating + the average offset of the puzzle's themes; overall rating and offsets learn from the same residual (offsets at half speed, +/-20 per step, +/-200 clamp, 2% decay toward zero). A weak theme goes negative while overall rating stays put. Weak themes get up to 1.6x selection weight, strong ones down to 0.5x, so you never get only your weakest theme.
- **Session curve (morning fatigue)**: puzzle 1 is a warm-up at -250. After that, target = rating + mode base (gentle -150 / balanced -50 / sharp +50) + a ramp up to +60/+100/+150 by the last puzzle. Never more than +150 above rating, never more than +120 above the previous puzzle.
- **Selection**: weighted random from a Gaussian (sigma 60) around the target, times theme weight, excluding recent IDs.
- **Calibration**: all constants live in `AdaptiveConfig`; they are reasoned defaults, not tuned. Tune with real attempt data.

## 5. Alarm architecture and iOS limits
- **iOS 26+: AlarmKit.** System alarm that rings through Silent/Focus, with Lock Screen UI and a secondary button that runs an App Intent (we use it to open the puzzle flow). Requires `NSAlarmKitUsageDescription` and user authorization.
- **Hard limit:** the user can always press the system **Stop** button; iOS gives no way to block it. We therefore (a) treat the full-screen puzzle flow as the intended path, and (b) in `StopAlarmIntent` re-arm a follow-up alarm 3 minutes later while puzzles remain. A determined user can still bypass this, and the app should say so plainly.
- **Below iOS 26:** a chain of 8 Time Sensitive local notifications. 30 s sound cap, no Silent-mode override, and Focus can suppress them. Weaker, and should be documented in-app.
- Apps cannot play audio indefinitely in the background; we do not claim to. No private APIs.
- Persistence: `AlarmSession` JSON in an App Group `UserDefaults` suite, readable from intents; alarms themselves persist in AlarmKit across restarts.

## 6. External APIs
**Chess.com PubAPI**: no auth, read-only JSON, rate limited. Make requests serially, send a descriptive User-Agent, honor 429, cache with ETag/Last-Modified.
- `GET https://api.chess.com/pub/player/{username}` -> profile (404 = no such user)
- `GET https://api.chess.com/pub/player/{username}/stats` -> `chess_rapid.last.rating`, `chess_blitz`, `chess_bullet`, and a `tactics` block where present.
- Game ratings are not puzzle ratings. Use them only to seed the initial estimate (with high RD).
- No public Chess.com API for training puzzles that I'm aware of (only a daily puzzle endpoint). Verify before relying on this; do not scrape.

**Puzzle data: Lichess puzzle database** (CC0): https://database.lichess.org/#puzzles, a CSV with `PuzzleId,FEN,Moves,Rating,RatingDeviation,Popularity,NbPlays,Themes,GameUrl,OpeningTags`. Bundle a filtered subset; a `PuzzleProvider` protocol allows other licensed sources. No credentials needed.

## 7. Setup (phase 1)
1. Create an iOS 26 App project "WakeMate" in Xcode, add these folders and a Unit Test target.
2. Add package `https://github.com/chesskit-app/chesskit-swift` and write `ChessKitPosition: ChessPosition` (phase 2).
3. Add `NSAlarmKitUsageDescription` to Info.plist and an App Group `group.com.wakemate.app`.
4. Run tests with Cmd-U.

> **Not compiled.** Written without Xcode available. AlarmKit usage follows Apple's current docs, but expect small fixes on first build.

---
## Phase 2 status
Done: ChessKit adapter, Lichess CSV parser + bundled provider, Chess.com client (profile/stats, errors), SwiftData models, `WakeSessionViewModel`, design system, `BoardView` (drag + tap, flips for Black, VoiceOver actions), `PuzzleFlowView` + celebration, tests.
Not done (Phase 3): onboarding + Chess.com connect UI, home dashboard, alarm editor, ringing screen, composition root/`@main`, streaks/XP/badges, progress and history screens, settings, ambient sounds, daily challenge, weekly summary.
Package dependency: `https://github.com/chesskit-app/chesskit-swift` (README showed 0.7+; latest seen 0.17.0, so check API drift).
Sample puzzles: 2 hand-authored. Add a filtered Lichess subset as `puzzles.csv` in the app bundle.

---
## Phase 3 status
Added: app entry + composition (`AppEnvironment`), ring coordinator (intent/notification -> full-screen flow), ringing screen,
home dashboard (next alarm, streak, XP/level, daily goal ring, daily challenge, practice), alarm editor, onboarding
(Chess.com / manual / assessment + morning preferences), progress dashboard (rating chart, themes, weekly summary, badges,
consistency), history with solution review and theme explanations, settings (board themes, haptics, routine timer,
soft background sound, Chess.com refresh), daily Chess.com rating refresh, safety-net follow-up alarms while solving,
XcodeGen project, GitHub Actions CI with screenshots, root Package.swift for Windows-testable core.

Known gaps: custom alarm sounds/vibration patterns (system default sound only; AlarmKit has no gradual volume ramp),
2 built-in sample puzzles (scripts/fetch_puzzles.py builds a ~1900-puzzle Lichess pack; CI runs it), assessment is only as good as the puzzle pack,
no Widget Extension (AlarmKit may require one for some presentations; add if the runtime asks), piece art is Unicode glyphs,
weekly summary is on-screen only (no notification), nothing in this repo has been compiled yet.
