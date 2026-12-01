# WakeMate

Alarm clock that makes you solve adaptive chess puzzles to dismiss it.
See ARCHITECTURE.md for design, algorithm and iOS limitations.

## Testing without a Mac (Windows)

An iOS app can only be built with Xcode on macOS. Three options:

### 1. GitHub Actions (recommended; no Mac needed)
1. Create a GitHub repository and push this folder (`git init`, `git add .`, `git commit`, `git push`).
2. Open the repo's **Actions** tab. `WakeMate CI` runs on every push.
3. It generates the Xcode project (XcodeGen), builds, runs every unit test on an iPhone simulator, and
   uploads **screenshots** of the onboarding, home, progress, history, settings and ringing screens
   as a downloadable artifact named `results` (with `test.log`).
4. If a step fails, open the log, copy the compiler errors and fix (or paste them to Claude).
Runner/Xcode availability changes; if `macos-latest` lacks Xcode 26, pick a newer runner label in `ios.yml`.

### 2. Just the core logic on Windows
`swift test` runs the adaptive engine, puzzle validation, alarm state machine, streak/XP/badges and
next-alarm tests with no Apple tooling. Install the Swift toolchain (swift.org) or use WSL2 + Ubuntu.

### 3. Rent a Mac in the cloud
Services such as MacinCloud give a remote macOS desktop with Xcode: `brew install xcodegen`,
`xcodegen generate`, open `WakeMate.xcodeproj`, press Cmd-U / Cmd-R.

### Real alarm behaviour needs a real iPhone
AlarmKit (silent-mode override, lock-screen UI, Stop/Solve buttons) cannot be verified in CI or reliably in
the Simulator. Putting the app on a phone requires an Apple Developer account (paid) for signing;
from Windows that means building in the cloud and distributing via TestFlight.

## Windows + VS Code workflow (no Mac, no iPhone)

One-time setup
1. Install VS Code, Git, GitHub CLI: `winget install Microsoft.VisualStudioCode Git.Git GitHub.cli`, then `gh auth login`.
2. VS Code extensions: **Swift** (swiftlang.swift-vscode) for syntax highlighting, and optionally **GitHub Actions**.
3. Create an empty GitHub repo, then in the VS Code terminal in this folder:
   `git init`, `git branch -M main`, `git remote add origin <your repo url>`.

Each edit-test cycle
```
powershell -File scripts/ci.ps1 -Message "describe change"
```
This pushes, waits for the macOS build, downloads screenshots to `ci-results\results\shots`, and on failure writes the
compiler/test errors to `ci-failure.log`. The CI also downloads a real Lichess puzzle pack (`scripts/fetch_puzzles.py`);
to use it locally run `pip install zstandard` then `python scripts/fetch_puzzles.py`.

Optional: `swift test` in the VS Code terminal runs the core logic tests locally if you install the Swift toolchain
for Windows (needs Visual Studio Build Tools) or use WSL2. CI runs the same tests on Linux anyway, so you can skip it.
