import SwiftUI
import SwiftData

struct HomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppEnvironment.self) private var env
    @Query(sort: [SortDescriptor(\AlarmModel.hour), SortDescriptor(\AlarmModel.minute)]) private var alarms: [AlarmModel]
    @Query private var attempts: [AttemptRecord]
    @Query private var completions: [WakeCompletion]
    @Query private var profiles: [SkillProfile]
    @AppStorage("dailyGoal") private var dailyGoal = 3
    @State private var editing: AlarmModel?
    @State private var adding = false
    @State private var session: SessionKind?

    private var skill: SkillEstimate? { profiles.first?.skill }
    private var snapshots: [AttemptSnapshot] { attempts.map(\.snapshot) }
    private var days: [Date] { completions.map(\.date) }
    private var solvedToday: Int { attempts.filter { $0.solved && Calendar.current.isDateInToday($0.date) }.count }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    hero
                    progressCard
                    HStack(spacing: 12) {
                        Button { session = .daily } label: { Label("Daily challenge", systemImage: "bolt.fill") }
                            .buttonStyle(WMSecondaryButton())
                        Button { session = .practice } label: { Label("Practice", systemImage: "puzzlepiece.fill") }
                            .buttonStyle(WMSecondaryButton())
                    }
                    alarmList
                }
                .padding()
            }
            .background(WM.background)
            .navigationTitle("WakeMate")
            .toolbar { Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel("Add alarm") }
            .sheet(isPresented: $adding) { AlarmEditorView(alarm: nil) }
            .sheet(item: $editing) { AlarmEditorView(alarm: $0) }
            .fullScreenCover(item: $session) { kind in
                PracticeFlowView(kind: kind, count: kind == .daily ? 1 : 3,
                                 mode: kind == .daily ? .sharp : .balanced) { session = nil }
            }
        }
    }

    // MARK: Hero

    private var hero: some View {
        TimelineView(.everyMinute) { tl in
            let specs = alarms.map { AlarmSpec(id: $0.id, hour: $0.hour, minute: $0.minute, weekdayNumbers: $0.weekdayNumbers, isEnabled: $0.isEnabled) }
            let next = NextAlarm.next(of: specs, after: tl.date)
            VStack(alignment: .leading, spacing: 6) {
                Text("Next alarm").font(.system(.subheadline, design: .rounded)).foregroundStyle(.white.opacity(0.85))
                if let next {
                    Text(next.date.formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 54, weight: .bold, design: .rounded)).foregroundStyle(.white)
                    Text("\(next.date.formatted(.dateTime.weekday(.wide))) · \(countdown(next.date, from: tl.date))")
                        .font(.system(.subheadline, design: .rounded)).foregroundStyle(.white.opacity(0.9))
                } else {
                    Text("No alarm set").font(.system(.title, design: .rounded).weight(.bold)).foregroundStyle(.white)
                    Text("Tap + to add one.").foregroundStyle(.white.opacity(0.9))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(20)
            .background(WM.sunriseGradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: WM.coral.opacity(0.3), radius: 14, y: 8)
            .accessibilityElement(children: .combine)
        }
    }

    private func countdown(_ d: Date, from now: Date) -> String {
        let m = max(0, Int(d.timeIntervalSince(now) / 60)), h = m / 60
        return h > 0 ? "in \(h) h \(m % 60) min" : "in \(m) min"
    }

    // MARK: Progress

    private var progressCard: some View {
        let streak = Gamification.streak(completionDays: days).current
        let xp = Gamification.totalXP(attempts: snapshots, alarmCompletions: completions.filter { $0.kind == "alarm" }.count,
                                      bonusCompletions: completions.filter { $0.kind != "alarm" }.count)
        let lvl = Gamification.level(forXP: xp)
        let goal = max(1, dailyGoal)
        return WMCard {
            VStack(spacing: 14) {
                HStack(spacing: 18) {
                    ZStack {
                        Circle().stroke(WM.ink.opacity(0.1), lineWidth: 8)
                        Circle().trim(from: 0, to: min(1, Double(solvedToday) / Double(goal)))
                            .stroke(WM.sunriseGradient, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(-90))
                        Text("\(solvedToday)/\(goal)").font(.system(.subheadline, design: .rounded).weight(.semibold)).foregroundStyle(WM.ink)
                    }
                    .frame(width: 64, height: 64)
                    .accessibilityElement().accessibilityLabel("\(solvedToday) of \(goal) puzzles solved today")
                    VStack(alignment: .leading, spacing: 4) {
                        Label("\(streak)-day streak", systemImage: "flame.fill").foregroundStyle(WM.coral)
                            .font(.system(.headline, design: .rounded))
                        if let skill {
                            Text("Puzzle rating \(Int(skill.rating))").font(.system(.subheadline, design: .rounded)).foregroundStyle(WM.ink)
                        }
                        if let g = profiles.first?.gameRating {
                            Text("Chess.com game rating \(g)").font(.caption).foregroundStyle(WM.ink.opacity(0.6))
                        }
                    }
                    Spacer()
                }
                VStack(alignment: .leading, spacing: 6) {
                    HStack { Text("Level \(lvl.level)").font(.system(.subheadline, design: .rounded).weight(.semibold)); Spacer(); Text("\(xp) XP").font(.caption) }
                        .foregroundStyle(WM.ink)
                    ProgressView(value: lvl.progress).tint(WM.sunrise)
                }
            }
        }
    }

    // MARK: Alarms

    private var alarmList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Alarms").font(.system(.title3, design: .rounded).weight(.semibold)).foregroundStyle(WM.ink)
            if alarms.isEmpty { Text("No alarms yet.").foregroundStyle(WM.ink.opacity(0.6)) }
            ForEach(alarms) { alarm in
                WMCard {
                    HStack {
                        Button { editing = alarm } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(timeString(alarm)).font(.system(size: 34, weight: .semibold, design: .rounded)).foregroundStyle(WM.ink)
                                Text("\(alarm.label.isEmpty ? "Alarm" : alarm.label) · \(daysSummary(alarm)) · \(alarm.puzzleCount) puzzles")
                                    .font(.caption).foregroundStyle(WM.ink.opacity(0.65))
                            }
                        }.buttonStyle(.plain)
                        Spacer()
                        Toggle("Enabled", isOn: Binding(get: { alarm.isEnabled }, set: { v in
                            alarm.isEnabled = v; try? context.save(); Task { await env.sync(alarm) }
                        })).labelsHidden()
                    }
                }
                .contextMenu {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        Task { try? await env.scheduler.cancel(alarm.id) }
                        context.delete(alarm); try? context.save()
                    }
                }
            }
        }
    }

    private func timeString(_ a: AlarmModel) -> String {
        (Calendar.current.date(bySettingHour: a.hour, minute: a.minute, second: 0, of: .now) ?? .now)
            .formatted(date: .omitted, time: .shortened)
    }
    private func daysSummary(_ a: AlarmModel) -> String {
        if a.weekdayNumbers.isEmpty { return "Once" }
        if a.weekdayNumbers.count == 7 { return "Every day" }
        let syms = Calendar.current.shortWeekdaySymbols
        return a.weekdayNumbers.sorted().map { syms[$0 - 1] }.joined(separator: " ")
    }
}
