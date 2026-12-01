import SwiftUI
import SwiftData
import UserNotifications

enum SessionKind: String, Identifiable {
    case alarm, daily, practice, assessment
    var id: String { rawValue }
    var doneTitle: String {
        switch self {
        case .alarm: return "You're up."
        case .daily: return "Daily challenge done."
        case .practice: return "Nice session."
        case .assessment: return "All set."
        }
    }
}

struct PuzzleFlowView: View {
    @State private var vm: WakeSessionViewModel
    let kind: SessionKind
    let onFinished: () -> Void

    @Environment(AppEnvironment.self) private var env
    @AppStorage("boardTheme") private var themeName = "sunrise"
    @AppStorage("ambientSound") private var ambient = false
    @AppStorage("routineMinutes") private var routineMinutes = 0
    @Query private var completions: [WakeCompletion]

    init(viewModel: WakeSessionViewModel, kind: SessionKind, onFinished: @escaping () -> Void) {
        _vm = State(initialValue: viewModel)
        self.kind = kind
        self.onFinished = onFinished
    }

    var body: some View {
        ZStack {
            WM.background.ignoresSafeArea()
            switch vm.stage {
            case .loading:
                ProgressView().tint(WM.sunrise).controlSize(.large)
            case .solving:
                solving
            case .celebrating:
                CelebrationView(title: kind.doneTitle, count: vm.session.requiredPuzzles,
                                note: kind == .alarm ? MotivationalMessages.afterAlarm(streak: streak) : nil,
                                routineMinutes: kind == .alarm ? routineMinutes : 0, onDone: onFinished)
            case .failed(let text):
                VStack(spacing: 16) {
                    Text(text).multilineTextAlignment(.center).foregroundStyle(WM.ink)
                    Button("Try again") { Task { await vm.retry() } }.buttonStyle(WMPrimaryButton())
                }.padding(32)
            }
        }
        .task { await vm.start() }
        .animation(.easeInOut(duration: 0.25), value: vm.stage)
        .onChange(of: vm.stage) { _, s in
            if s == .solving && ambient { env.ambient.start() }
            if s == .celebrating { env.ambient.stop() }
        }
        .onDisappear { env.ambient.stop() }
    }

    private var streak: Int { Gamification.streak(completionDays: completions.map(\.date)).current }

    private var solving: some View {
        VStack(spacing: 18) {
            progress
            Text(vm.sideToMoveIsWhite ? "White to move" : "Black to move")
                .font(.system(.title3, design: .rounded).weight(.semibold)).foregroundStyle(WM.ink)
            BoardView(fen: vm.fen, hintSquare: vm.hintSquare, theme: .named(themeName)) { uci in
                Task { await vm.submitMove(uci) }
            }
            .padding(.horizontal, 12)
            Text(vm.message ?? " ")
                .font(.system(.headline, design: .rounded)).foregroundStyle(WM.coral)
                .frame(height: 24).accessibilityAddTraits(.updatesFrequently)
            HStack(spacing: 12) {
                Button("Hint") { vm.hint() }.buttonStyle(WMSecondaryButton())
                if vm.canSkip { Button("Skip this one") { Task { await vm.skip() } }.buttonStyle(WMSecondaryButton()) }
                if kind == .alarm {
                    Button("Snooze") { Task { if await vm.snooze() { onFinished() } } }.buttonStyle(WMSecondaryButton())
                } else {
                    Button("Close") { onFinished() }.buttonStyle(WMSecondaryButton())
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 16)
    }

    private var progress: some View {
        HStack(spacing: 8) {
            ForEach(0..<vm.session.requiredPuzzles, id: \.self) { i in
                Capsule().fill(i < vm.session.solved ? WM.sunrise : WM.ink.opacity(0.15)).frame(height: 8)
            }
        }
        .padding(.horizontal, 24)
        .accessibilityElement()
        .accessibilityLabel("\(vm.session.solved) of \(vm.session.requiredPuzzles) puzzles solved")
    }
}

struct CelebrationView: View {
    let title: String
    let count: Int
    let note: String?
    let routineMinutes: Int
    let onDone: () -> Void
    @State private var risen = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            Circle().fill(WM.sunriseGradient).frame(width: 140, height: 140)
                .overlay(Image(systemName: "sun.max.fill").font(.system(size: 64)).foregroundStyle(.white))
                .scaleEffect(risen || reduceMotion ? 1 : 0.6).opacity(risen || reduceMotion ? 1 : 0)
            Text(title).font(.system(.largeTitle, design: .rounded).weight(.bold)).foregroundStyle(WM.ink)
            Text("\(count) puzzle\(count == 1 ? "" : "s") solved.")
                .font(.system(.body, design: .rounded)).foregroundStyle(WM.ink.opacity(0.7))
            if let note { Text(note).font(.system(.callout, design: .rounded)).foregroundStyle(WM.ink.opacity(0.7)).multilineTextAlignment(.center) }
            if routineMinutes > 0 { RoutineTimerView(minutes: routineMinutes) }
            Spacer()
            Button("Start my day", action: onDone).buttonStyle(WMPrimaryButton()).padding(.horizontal, 32).padding(.bottom, 24)
        }
        .padding(.horizontal, 24)
        .onAppear { withAnimation(.spring(duration: 0.8)) { risen = true } }
    }
}

struct RoutineTimerView: View {
    let minutes: Int
    @State private var endsAt: Date?
    var body: some View {
        if let endsAt {
            TimelineView(.periodic(from: .now, by: 1)) { tl in
                let left = max(0, Int(endsAt.timeIntervalSince(tl.date)))
                Text(String(format: "%d:%02d", left / 60, left % 60))
                    .font(.system(.largeTitle, design: .rounded).monospacedDigit()).foregroundStyle(WM.ink)
            }
        } else {
            Button("Start \(minutes)-min routine timer") { start() }.buttonStyle(WMSecondaryButton())
        }
    }
    private func start() {
        let secs = Double(minutes) * 60
        endsAt = Date().addingTimeInterval(secs)
        Task {
            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
            let c = UNMutableNotificationContent(); c.title = "Routine timer done"; c.sound = .default
            let t = UNTimeIntervalNotificationTrigger(timeInterval: secs, repeats: false)
            try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "routine", content: c, trigger: t))
        }
    }
}

/// Daily challenge / free practice: same puzzle flow, no alarm attached.
struct PracticeFlowView: View {
    let kind: SessionKind
    let count: Int
    let mode: MorningDifficulty
    let onClose: () -> Void
    @Environment(\.modelContext) private var context
    @Environment(AppEnvironment.self) private var env
    @Query private var profiles: [SkillProfile]
    @State private var vm: WakeSessionViewModel?

    var body: some View {
        ZStack {
            if let vm { PuzzleFlowView(viewModel: vm, kind: kind, onFinished: onClose) }
            else { ProgressView() }
        }
        .task {
            guard vm == nil, let profile = profiles.first else { return }
            vm = WakeSessionViewModel(
                session: AlarmSession(alarmID: UUID(), requiredPuzzles: count, maxSnoozes: 0),
                skill: profile.skill, mode: mode, provider: env.puzzles, store: InMemorySessionStore(),
                recorder: SwiftDataAttemptRecorder(context: context, profile: profile, kind: kind.rawValue),
                scheduler: NoopAlarmScheduler(), safetyNet: false)
        }
    }
}
