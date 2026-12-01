import SwiftUI
import SwiftData
import Charts

struct ProgressDashboardView: View {
    @Query(sort: \AttemptRecord.date) private var attempts: [AttemptRecord]
    @Query private var completions: [WakeCompletion]
    @Query private var profiles: [SkillProfile]
    @Query private var alarms: [AlarmModel]

    private var snaps: [AttemptSnapshot] { attempts.map(\.snapshot) }

    var body: some View {
        let alarmCount = completions.filter { $0.kind == "alarm" }.count
        let xp = Gamification.totalXP(attempts: snaps, alarmCompletions: alarmCount, bonusCompletions: completions.count - alarmCount)
        let lvl = Gamification.level(forXP: xp)
        let streaks = Gamification.streak(completionDays: completions.map(\.date))
        let life = Gamification.lifetime(attempts: snaps, completionDays: completions.map(\.date), alarmCompletions: alarmCount)
        let week = Gamification.weekly(attempts: snaps)
        let expected = Set(alarms.filter(\.isEnabled).flatMap(\.weekdayNumbers))
        let consistency = Gamification.consistency(completionDays: completions.map(\.date), expectedWeekdays: expected)

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    WMCard {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack { Text("Level \(lvl.level)").font(.system(.title2, design: .rounded).weight(.bold)); Spacer(); Text("\(xp) XP") }
                            ProgressView(value: lvl.progress).tint(WM.sunrise)
                            HStack(spacing: 18) {
                                stat("Streak", "\(streaks.current)")
                                stat("Best", "\(streaks.best)")
                                stat("Consistency", consistency.map { "\(Int($0 * 100))%" } ?? "–")
                            }
                        }.foregroundStyle(WM.ink)
                    }
                    ratingChart
                    weekly(week)
                    themeCard
                    badges(life)
                }.padding()
            }
            .background(WM.background)
            .navigationTitle("Progress")
        }
    }

    private func stat(_ t: String, _ v: String) -> some View {
        VStack { Text(v).font(.system(.title3, design: .rounded).weight(.semibold)); Text(t).font(.caption).opacity(0.65) }
            .frame(maxWidth: .infinity)
    }

    private var ratingChart: some View {
        WMCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Puzzle rating").font(.system(.headline, design: .rounded)).foregroundStyle(WM.ink)
                if attempts.count < 2 {
                    Text("Solve a few puzzles to see your trend.").font(.caption).foregroundStyle(WM.ink.opacity(0.6))
                } else {
                    Chart(attempts.suffix(80), id: \.persistentModelID) {
                        LineMark(x: .value("Date", $0.date), y: .value("Rating", $0.ratingAfter)).foregroundStyle(WM.sunrise).interpolationMethod(.monotone)
                    }
                    .chartYScale(domain: .automatic(includesZero: false)).frame(height: 160)
                }
            }
        }
    }

    private func weekly(_ w: WeeklySummary) -> some View {
        WMCard {
            VStack(alignment: .leading, spacing: 6) {
                Text("This week").font(.system(.headline, design: .rounded))
                Text("\(w.solved) of \(w.attempted) puzzles solved")
                if w.solved > 0 { Text("Average \(Int(w.averageSeconds)) s per solve") }
                if w.attempted > 0 { Text("Rating \(w.ratingChange >= 0 ? "+" : "")\(Int(w.ratingChange))") }
                if let s = w.strongestTheme { Text("Strongest: \(ThemeGlossary.displayName(s))") }
                if let s = w.weakestTheme { Text("Worth practising: \(ThemeGlossary.displayName(s))") }
            }
            .font(.system(.subheadline, design: .rounded)).foregroundStyle(WM.ink).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var themeCard: some View {
        let offsets = (profiles.first?.skill.themeOffsets ?? [:]).sorted { $0.value > $1.value }
        return WMCard {
            VStack(alignment: .leading, spacing: 8) {
                Text("Tactical themes").font(.system(.headline, design: .rounded)).foregroundStyle(WM.ink)
                if offsets.isEmpty { Text("Appears after a few puzzles.").font(.caption).foregroundStyle(WM.ink.opacity(0.6)) }
                else {
                    Chart(offsets, id: \.key) {
                        BarMark(x: .value("Relative strength", $0.value), y: .value("Theme", ThemeGlossary.displayName($0.key)))
                            .foregroundStyle($0.value >= 0 ? WM.sunrise : WM.coral)
                    }
                    .frame(height: CGFloat(max(1, offsets.count)) * 32)
                    Text("Right of centre = stronger than your overall rating. Weaker themes show up a little more often.")
                        .font(.caption).foregroundStyle(WM.ink.opacity(0.6))
                }
            }
        }
    }

    private func badges(_ life: LifetimeStats) -> some View {
        WMCard {
            VStack(alignment: .leading, spacing: 10) {
                Text("Badges").font(.system(.headline, design: .rounded)).foregroundStyle(WM.ink)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 10)], spacing: 10) {
                    ForEach(Badge.allCases) { b in
                        let on = b.isEarned(life)
                        HStack(spacing: 8) {
                            Image(systemName: on ? b.symbol : "lock.fill").foregroundStyle(on ? WM.sunrise : WM.ink.opacity(0.3))
                            VStack(alignment: .leading) {
                                Text(b.title).font(.caption.weight(.semibold)); Text(b.detail).font(.caption2).opacity(0.65)
                            }
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(WM.ink).opacity(on ? 1 : 0.6)
                        .accessibilityElement(children: .combine).accessibilityLabel("\(b.title), \(on ? "earned" : "locked"). \(b.detail)")
                    }
                }
            }
        }
    }
}
