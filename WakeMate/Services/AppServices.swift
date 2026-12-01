import Foundation
import Observation
import SwiftData

@MainActor @Observable
final class AppEnvironment {
    let scheduler: AlarmScheduling
    let sessionStore: AlarmSessionStoring
    let puzzles: PuzzleProviding
    let chessCom: ChessComServing
    let ambient = AmbientSoundPlayer()

    init(scheduler: AlarmScheduling = AlarmSchedulerFactory.make(),
         sessionStore: AlarmSessionStoring = UserDefaultsSessionStore(),
         puzzles: PuzzleProviding = CSVPuzzleProvider(),
         chessCom: ChessComServing = ChessComClient()) {
        self.scheduler = scheduler; self.sessionStore = sessionStore
        self.puzzles = puzzles; self.chessCom = chessCom
    }

    /// Re-registers an alarm with the system after create/edit/toggle.
    func sync(_ alarm: AlarmModel) async {
        try? await scheduler.cancel(alarm.id)
        guard alarm.isEnabled else { return }
        try? await scheduler.schedule(alarm.request)
    }
}

/// Refreshes the Chess.com GAME rating at most once a day. Silent on failure (offline is fine).
@MainActor
enum RatingRefresher {
    static func refreshIfNeeded(profile: SkillProfile?, client: ChessComServing, context: ModelContext) async {
        guard let p = profile, let user = p.chessComUsername else { return }
        if let last = p.lastRatingRefresh, Date().timeIntervalSince(last) < 86_400 { return }
        guard let stats = try? await client.stats(username: user) else { return }
        let cat = RatingCategory(rawValue: p.preferredCategoryRaw ?? "") ?? .rapid
        p.gameRating = stats.rating(for: cat)
        p.lastRatingRefresh = .now
        try? context.save()
    }
}

#if DEBUG
/// Launch with `-demoData` to populate realistic history (used for CI screenshots).
@MainActor
enum DemoData {
    static func seed(into ctx: ModelContext) {
        guard ((try? ctx.fetchCount(FetchDescriptor<SkillProfile>())) ?? 0) == 0 else { return }
        var skill = SkillEstimate(rating: 1062, deviation: 110)
        skill.themeOffsets = ["fork": -55, "pin": 10, "mateIn1": 60, "backRankMate": 40, "discoveredAttack": -20]
        let p = SkillProfile(skill: skill, chessComUsername: "demo")
        p.gameRating = 1015; p.preferredCategoryRaw = "rapid"
        ctx.insert(p)
        ctx.insert(AlarmModel(label: "Weekday focus", hour: 6, minute: 45, puzzleCount: 3))
        ctx.insert(AlarmModel(label: "Weekend", hour: 8, minute: 30, weekdayNumbers: [1, 7], isEnabled: false))
        let themes = ["fork", "pin", "mateIn1", "backRankMate", "discoveredAttack"]
        var rating = 950.0, seedv = 7
        func rnd() -> Int { seedv = (seedv &* 1103515245 &+ 12345) & 0x7fffffff; return seedv }
        for dayAgo in stride(from: 20, through: 0, by: -1) where dayAgo % 7 != 3 {
            let day = Calendar.current.date(byAdding: .day, value: -dayAgo, to: .now)!
            let wake = Calendar.current.date(bySettingHour: 6, minute: 50, second: 0, of: day)!
            for i in 0..<3 {
                let solved = rnd() % 5 != 0
                let wrong = solved ? rnd() % 2 : 2
                let after = rating + (solved ? Double(8 + rnd() % 8) : -Double(6 + rnd() % 6))
                ctx.insert(AttemptRecord(puzzleID: "wm000\(1 + rnd() % 2)", date: wake.addingTimeInterval(Double(i) * 70),
                                         solved: solved, wrongMoves: wrong, hintsUsed: rnd() % 6 == 0 ? 1 : 0,
                                         seconds: Double(14 + rnd() % 40), puzzleRating: rating + Double(rnd() % 80) - 40,
                                         themes: [themes[rnd() % themes.count]], ratingBefore: rating, ratingAfter: after))
                rating = after
            }
            ctx.insert(WakeCompletion(date: wake.addingTimeInterval(240), kind: "alarm", puzzles: 3, snoozes: rnd() % 2, seconds: 210))
        }
        try? ctx.save()
    }
}
#endif
