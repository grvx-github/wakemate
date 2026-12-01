// swift-tools-version:5.9
// Lets the platform-independent logic (adaptive engine, puzzle validation, alarm state
// machine, streaks/XP/badges, next-alarm maths) be tested with plain `swift test` on
// Windows, Linux or macOS. The iOS app itself is built from project.yml (XcodeGen).
import PackageDescription

let package = Package(
    name: "WakeMateCore",
    targets: [
        .target(
            name: "WakeMate",
            path: "WakeMate/Core",
            sources: ["Puzzle/AdaptiveEngine.swift", "Chess/PuzzleSession.swift",
                      "Alarm/AlarmSession.swift", "Gamification.swift", "Content.swift"]
        ),
        .testTarget(
            name: "WakeMateCoreTests",
            dependencies: ["WakeMate"],
            path: "WakeMateTests",
            sources: ["AdaptiveEngineTests.swift", "PuzzleSessionTests.swift",
                      "AlarmSessionTests.swift", "GamificationTests.swift"]
        )
    ]
)
