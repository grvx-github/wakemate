import Foundation

// Pure, Foundation-only logic: streaks, XP, badges, weekly summary, next-alarm maths.
// Deliberately free of SwiftData/SwiftUI so it can be tested anywhere (including Windows).

public struct AttemptSnapshot: Sendable, Equatable {
    public let date: Date
    public let solved: Bool
    public let wrongMoves: Int
    public let hintsUsed: Int
    public let seconds: Double
    public let themes: [String]
    public let ratingBefore: Double
    public let ratingAfter: Double
    public init(date: Date, solved: Bool, wrongMoves: Int, hintsUsed: Int, seconds: Double,
                themes: [String], ratingBefore: Double, ratingAfter: Double) {
        self.date = date; self.solved = solved; self.wrongMoves = wrongMoves; self.hintsUsed = hintsUsed
        self.seconds = seconds; self.themes = themes; self.ratingBefore = ratingBefore; self.ratingAfter = ratingAfter
    }
    public var isClean: Bool { solved && wrongMoves == 0 && hintsUsed == 0 }
}

public struct WeeklySummary: Equatable, Sendable {
    public var solved = 0
    public var attempted = 0
    public var averageSeconds = 0.0
    public var ratingChange = 0.0
    public var strongestTheme: String?
    public var weakestTheme: String?
}

public struct LifetimeStats: Sendable {
    public var completions = 0
    public var bestStreak = 0
    public var solvedPuzzles = 0
    public var cleanSolves = 0
    public var ratingGain = 0.0
    public init() {}
}

public enum Badge: String, CaseIterable, Identifiable, Sendable {
    case firstWake, streak3, streak7, streak30, puzzles50, puzzles250, clean25, climber
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .firstWake: return "First sunrise"
        case .streak3: return "Three in a row"
        case .streak7: return "Full week"
        case .streak30: return "Month of mornings"
        case .puzzles50: return "50 puzzles"
        case .puzzles250: return "250 puzzles"
        case .clean25: return "Clean sweep"
        case .climber: return "Climber"
        }
    }
    public var detail: String {
        switch self {
        case .firstWake: return "Finish your first wake-up."
        case .streak3: return "Wake up with puzzles 3 days running."
        case .streak7: return "A 7-day streak."
        case .streak30: return "A 30-day streak."
        case .puzzles50: return "Solve 50 puzzles."
        case .puzzles250: return "Solve 250 puzzles."
        case .clean25: return "25 puzzles with no mistakes or hints."
        case .climber: return "Gain 100 puzzle rating points."
        }
    }
    public var symbol: String {
        switch self {
        case .firstWake: return "sunrise.fill"
        case .streak3, .streak7, .streak30: return "flame.fill"
        case .puzzles50, .puzzles250: return "puzzlepiece.fill"
        case .clean25: return "checkmark.seal.fill"
        case .climber: return "chart.line.uptrend.xyaxis"
        }
    }
    public func isEarned(_ s: LifetimeStats) -> Bool {
        switch self {
        case .firstWake: return s.completions >= 1
        case .streak3: return s.bestStreak >= 3
        case .streak7: return s.bestStreak >= 7
        case .streak30: return s.bestStreak >= 30
        case .puzzles50: return s.solvedPuzzles >= 50
        case .puzzles250: return s.solvedPuzzles >= 250
        case .clean25: return s.cleanSolves >= 25
        case .climber: return s.ratingGain >= 100
        }
    }
}

public struct AlarmSpec: Sendable {
    public let id: UUID
    public let hour: Int
    public let minute: Int
    public let weekdayNumbers: [Int]     // 1 = Sunday ... 7 = Saturday; empty = one-time/daily
    public let isEnabled: Bool
    public init(id: UUID, hour: Int, minute: Int, weekdayNumbers: [Int], isEnabled: Bool) {
        self.id = id; self.hour = hour; self.minute = minute
        self.weekdayNumbers = weekdayNumbers; self.isEnabled = isEnabled
    }
}

public enum NextAlarm {
    public static func date(for spec: AlarmSpec, after now: Date, calendar: Calendar = .current) -> Date? {
        guard spec.isEnabled else { return nil }
        let days = Set(spec.weekdayNumbers)
        for offset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: now),
                  let candidate = calendar.date(bySettingHour: spec.hour, minute: spec.minute, second: 0, of: day),
                  candidate > now else { continue }
            if days.isEmpty || days.contains(calendar.component(.weekday, from: candidate)) { return candidate }
        }
        return nil
    }

    public static func next(of specs: [AlarmSpec], after now: Date, calendar: Calendar = .current) -> (id: UUID, date: Date)? {
        specs.compactMap { s in date(for: s, after: now, calendar: calendar).map { (s.id, $0) } }
             .min { $0.1 < $1.1 }
    }
}

public enum Gamification {
    /// Current streak counts today if done, otherwise yesterday, so a morning you haven't
    /// reached yet never shows as a broken streak.
    public static func streak(completionDays: [Date], today: Date = .now,
                              calendar: Calendar = .current) -> (current: Int, best: Int) {
        let days = Set(completionDays.map { calendar.startOfDay(for: $0) })
        let t = calendar.startOfDay(for: today)
        var cursor = days.contains(t) ? t : calendar.date(byAdding: .day, value: -1, to: t)!
        var current = 0
        while days.contains(cursor) {
            current += 1
            cursor = calendar.date(byAdding: .day, value: -1, to: cursor)!
        }
        var best = 0, run = 0
        var prev: Date?
        for d in days.sorted() {
            if let p = prev, calendar.date(byAdding: .day, value: 1, to: p) == d { run += 1 } else { run = 1 }
            best = max(best, run)
            prev = d
        }
        return (current, max(best, current))
    }

    public static func totalXP(attempts: [AttemptSnapshot], alarmCompletions: Int, bonusCompletions: Int) -> Int {
        let puzzleXP = attempts.filter(\.solved).reduce(0) { $0 + 10 + ($1.isClean ? 5 : 0) }
        return puzzleXP + 20 * alarmCompletions + 10 * bonusCompletions
    }

    public static func level(forXP xp: Int) -> (level: Int, progress: Double) {
        let l = Int((Double(max(0, xp)) / 50).squareRoot()) + 1
        let start = 50 * (l - 1) * (l - 1), end = 50 * l * l
        return (l, Double(xp - start) / Double(end - start))
    }

    public static func lifetime(attempts: [AttemptSnapshot], completionDays: [Date], alarmCompletions: Int,
                                today: Date = .now, calendar: Calendar = .current) -> LifetimeStats {
        var s = LifetimeStats()
        s.completions = alarmCompletions
        s.bestStreak = streak(completionDays: completionDays, today: today, calendar: calendar).best
        s.solvedPuzzles = attempts.filter(\.solved).count
        s.cleanSolves = attempts.filter(\.isClean).count
        if let first = attempts.min(by: { $0.date < $1.date }), let last = attempts.max(by: { $0.date < $1.date }) {
            s.ratingGain = last.ratingAfter - first.ratingBefore
        }
        return s
    }

    public static func weekly(attempts: [AttemptSnapshot], now: Date = .now) -> WeeklySummary {
        let recent = attempts.filter { $0.date >= now.addingTimeInterval(-7 * 86_400) }.sorted { $0.date < $1.date }
        var w = WeeklySummary()
        w.attempted = recent.count
        let solved = recent.filter(\.solved)
        w.solved = solved.count
        if !solved.isEmpty { w.averageSeconds = solved.map(\.seconds).reduce(0, +) / Double(solved.count) }
        if let f = recent.first, let l = recent.last { w.ratingChange = l.ratingAfter - f.ratingBefore }

        var tally: [String: (solved: Int, total: Int)] = [:]
        for a in recent { for t in a.themes { var v = tally[t] ?? (0, 0); v.total += 1; if a.solved { v.solved += 1 }; tally[t] = v } }
        var rated: [(theme: String, rate: Double)] = []
        for (theme, counts) in tally where counts.total >= 3 {
            rated.append((theme: theme, rate: Double(counts.solved) / Double(counts.total)))
        }
        rated.sort { (a: (theme: String, rate: Double), b: (theme: String, rate: Double)) -> Bool in
            if a.rate != b.rate { return a.rate > b.rate }
            return a.theme < b.theme
        }
        w.strongestTheme = rated.first?.theme
        if let weakest = rated.last, weakest.theme != rated.first?.theme { w.weakestTheme = weakest.theme }
        return w
    }

    /// Share of expected mornings (last `windowDays`) completed. Today only counts once done.
    public static func consistency(completionDays: [Date], expectedWeekdays: Set<Int>, today: Date = .now,
                                   windowDays: Int = 14, calendar: Calendar = .current) -> Double? {
        let done = Set(completionDays.map { calendar.startOfDay(for: $0) })
        let t = calendar.startOfDay(for: today)
        var expected = 0, hit = 0
        for i in 0..<windowDays {
            let d = calendar.date(byAdding: .day, value: -i, to: t)!
            if i == 0 && !done.contains(d) { continue }
            let wd = calendar.component(.weekday, from: d)
            if expectedWeekdays.isEmpty || expectedWeekdays.contains(wd) {
                expected += 1
                if done.contains(d) { hit += 1 }
            }
        }
        return expected == 0 ? nil : Double(hit) / Double(expected)
    }
}
