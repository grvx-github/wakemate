import SwiftUI
import SwiftData

struct OnboardingView: View {
    enum LevelPath { case chessCom, manual, assessment }

    @Environment(\.modelContext) private var context
    @Environment(AppEnvironment.self) private var env

    @State private var step = 0
    @State private var path: LevelPath?
    // Chess.com
    @State private var username = ""
    @State private var checking = false
    @State private var errorText: String?
    @State private var profile: ChessComProfile?
    @State private var stats: ChessComStats?
    @State private var category: RatingCategory = .rapid
    // Manual / assessment
    @State private var manualRating = 1000.0
    @State private var assessed: SkillEstimate?
    @State private var showAssessment = false
    // Morning preferences
    @State private var wake = Calendar.current.date(bySettingHour: 7, minute: 0, second: 0, of: .now) ?? .now
    @State private var days: Set<Int> = [2, 3, 4, 5, 6]
    @State private var puzzles = 3
    @State private var difficulty: MorningDifficulty = .balanced
    @State private var dailyGoal = 3
    @State private var saving = false

    var body: some View {
        ZStack {
            WM.background.ignoresSafeArea()
            VStack(spacing: 20) {
                ProgressView(value: Double(step + 1), total: 4).tint(WM.sunrise).padding(.horizontal)
                ScrollView { content.padding(.horizontal, 24).padding(.vertical, 8) }
                footer
            }
            .padding(.top, 12)
        }
        .fullScreenCover(isPresented: $showAssessment) {
            AssessmentFlow { skill in assessed = skill; showAssessment = false; step = 2 }
        }
    }

    @ViewBuilder private var content: some View {
        switch step {
        case 0: welcome
        case 1: levelChoice
        case 2: levelDetail
        default: preferences
        }
    }

    private func heading(_ title: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(.largeTitle, design: .rounded).weight(.bold)).foregroundStyle(WM.ink)
            Text(sub).font(.system(.body, design: .rounded)).foregroundStyle(WM.ink.opacity(0.7))
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 24) {
            Circle().fill(WM.sunriseGradient).frame(width: 110, height: 110)
                .overlay(Image(systemName: "sun.max.fill").font(.system(size: 52)).foregroundStyle(.white))
            heading("Wake up to chess.", "An alarm that asks you to solve a few chess puzzles before it lets go. Puzzles adapt to your level, so mornings feel like a workout, not a punishment.")
        }
    }

    private var levelChoice: some View {
        VStack(spacing: 14) {
            heading("Where are you at?", "This only sets your starting point. It adjusts after every puzzle.")
            choice("Use my Chess.com account", "We read your public ratings.", "person.crop.circle", .chessCom)
            choice("Enter my rating", "Estimate it yourself.", "slider.horizontal.3", .manual)
            choice("Quick assessment", "Five puzzles to calibrate.", "puzzlepiece.fill", .assessment)
        }
    }

    private func choice(_ t: String, _ s: String, _ icon: String, _ p: LevelPath) -> some View {
        Button { path = p; if p == .assessment { showAssessment = true } else { step = 2 } } label: {
            WMCard {
                HStack(spacing: 14) {
                    Image(systemName: icon).font(.title2).foregroundStyle(WM.sunrise).frame(width: 36)
                    VStack(alignment: .leading) {
                        Text(t).font(.system(.headline, design: .rounded)).foregroundStyle(WM.ink)
                        Text(s).font(.caption).foregroundStyle(WM.ink.opacity(0.65))
                    }
                    Spacer()
                }
            }
        }.buttonStyle(.plain)
    }

    @ViewBuilder private var levelDetail: some View {
        switch path {
        case .chessCom: chessComStep
        case .assessment:
            heading("Assessment done", "Starting estimate: about \(Int((assessed ?? SkillEstimate(rating: 800)).rating)). It keeps refining as you solve.")
        default:
            VStack(alignment: .leading, spacing: 16) {
                heading("Your rating", "A rough guess is fine.")
                Text("\(Int(manualRating))").font(.system(size: 56, weight: .bold, design: .rounded)).foregroundStyle(WM.sunrise)
                Slider(value: $manualRating, in: 400...2400, step: 50).tint(WM.sunrise)
                Text(manualRating < 900 ? "Beginner" : manualRating < 1400 ? "Casual club player" : manualRating < 1900 ? "Strong club player" : "Advanced")
                    .foregroundStyle(WM.ink.opacity(0.7))
            }
        }
    }

    private var chessComStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            heading("Chess.com username", "Your game rating seeds your starting level. It isn't the same as puzzle strength, so we'll fine-tune it quickly.")
            TextField("username", text: $username).textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            Button(checking ? "Checking…" : "Look up") { Task { await lookUp() } }
                .buttonStyle(WMPrimaryButton()).disabled(checking || username.trimmingCharacters(in: .whitespaces).isEmpty)
            if let errorText { Text(errorText).foregroundStyle(WM.coral) }
            if let profile, let stats {
                WMCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(profile.name ?? profile.username).font(.system(.headline, design: .rounded)).foregroundStyle(WM.ink)
                        Picker("Rating", selection: $category) {
                            ForEach(RatingCategory.allCases.filter { stats.rating(for: $0) != nil }, id: \.self) {
                                Text("\($0.rawValue.capitalized) \(stats.rating(for: $0) ?? 0)").tag($0)
                            }
                        }.pickerStyle(.segmented)
                    }
                }
            }
        }
    }

    private var preferences: some View {
        VStack(alignment: .leading, spacing: 18) {
            heading("Your mornings", "You can change all of this later.")
            DatePicker("Wake time", selection: $wake, displayedComponents: .hourAndMinute)
            DayChips(selection: $days)
            Stepper("Puzzles per alarm: \(puzzles)", value: $puzzles, in: 1...10)
            Picker("Difficulty", selection: $difficulty) {
                Text("Gentle").tag(MorningDifficulty.gentle); Text("Balanced").tag(MorningDifficulty.balanced); Text("Sharp").tag(MorningDifficulty.sharp)
            }.pickerStyle(.segmented)
            Stepper("Daily goal: \(dailyGoal) puzzles", value: $dailyGoal, in: 1...20)
            Text("On iOS 26.1 and later WakeMate uses system alarms. iOS always lets you press Stop on an alarm, so if you stop it early, WakeMate sets a follow-up alarm a few minutes later until your puzzles are done.")
                .font(.caption).foregroundStyle(WM.ink.opacity(0.6))
        }
        .foregroundStyle(WM.ink)
    }

    private var footer: some View {
        HStack {
            if step > 0 { Button("Back") { step -= 1 }.buttonStyle(WMSecondaryButton()) }
            Button(step == 3 ? (saving ? "Setting up…" : "Finish") : "Continue") { next() }
                .buttonStyle(WMPrimaryButton()).disabled(!canContinue || saving)
        }
        .padding(.horizontal, 24).padding(.bottom, 16)
    }

    private var canContinue: Bool {
        switch step {
        case 1: return false                    // chosen by tapping a card
        case 2: return path != .chessCom || stats != nil
        default: return true
        }
    }

    private func next() {
        if step == 3 { Task { await finish() } } else { step += 1 }
    }

    private func lookUp() async {
        checking = true; errorText = nil; profile = nil; stats = nil
        defer { checking = false }
        do {
            let p = try await env.chessCom.profile(username: username)
            let s = try await env.chessCom.stats(username: username)
            guard let first = RatingCategory.allCases.first(where: { s.rating(for: $0) != nil }) else {
                errorText = "No rated games found for that account. Try entering a rating instead."; return
            }
            profile = p; stats = s; category = s.rating(for: .rapid) != nil ? .rapid : first
        } catch ChessComError.notFound { errorText = "No Chess.com account with that name."
        } catch ChessComError.rateLimited { errorText = "Chess.com is busy. Try again in a minute."
        } catch { errorText = "Couldn't reach Chess.com. You can enter a rating instead." }
    }

    private func finish() async {
        saving = true
        let skill: SkillEstimate
        switch path {
        case .chessCom: skill = SkillSeeder.seed(rating: stats?.rating(for: category) ?? 800)
        case .assessment: skill = assessed ?? SkillEstimate(rating: 800, deviation: 350)
        default: skill = SkillSeeder.seed(rating: Int(manualRating))
        }
        let c = Calendar.current.dateComponents([.hour, .minute], from: wake)
        let alarm = AlarmModel(hour: c.hour ?? 7, minute: c.minute ?? 0, weekdayNumbers: days.sorted(),
                               puzzleCount: puzzles, morningDifficulty: difficulty)
        context.insert(alarm)
        try? context.save()
        _ = try? await env.scheduler.requestAuthorization()
        await env.sync(alarm)
        UserDefaults.standard.set(dailyGoal, forKey: "dailyGoal")
        let p = SkillProfile(skill: skill, chessComUsername: path == .chessCom ? username.lowercased() : nil)
        p.preferredCategoryRaw = category.rawValue
        p.gameRating = path == .chessCom ? stats?.rating(for: category) : nil
        context.insert(p)                       // last: this flips the app out of onboarding
        try? context.save()
    }
}

/// Five puzzles from a deliberately uncertain starting point. Not saved as history.
struct AssessmentFlow: View {
    let onDone: (SkillEstimate) -> Void
    @Environment(AppEnvironment.self) private var env
    @State private var vm: WakeSessionViewModel?

    var body: some View {
        ZStack {
            if let vm { PuzzleFlowView(viewModel: vm, kind: .assessment) { onDone(vm.skill) } }
            else { ProgressView() }
        }
        .task {
            guard vm == nil else { return }
            vm = WakeSessionViewModel(
                session: AlarmSession(alarmID: UUID(), requiredPuzzles: 5, maxSnoozes: 0),
                skill: SkillEstimate(rating: 800, deviation: 350), mode: .sharp, provider: env.puzzles,
                store: InMemorySessionStore(), recorder: NoopAttemptRecorder(), scheduler: NoopAlarmScheduler(), safetyNet: false)
        }
    }
}
