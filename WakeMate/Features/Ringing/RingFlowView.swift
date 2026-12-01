import SwiftUI
import SwiftData

/// Full-screen wake-up: ringing card first, then the puzzle flow.
struct RingFlowView: View {
    let ring: RingCoordinator.ActiveRing
    let onClose: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(AppEnvironment.self) private var env
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query private var profiles: [SkillProfile]
    @State private var vm: WakeSessionViewModel?
    @State private var solving = false
    @State private var pulse = false

    var body: some View {
        ZStack {
            if let vm, solving {
                PuzzleFlowView(viewModel: vm, kind: .alarm, onFinished: onClose)
            } else {
                ringing
            }
        }
        .task { build() }
        .interactiveDismissDisabled()
    }

    private var timeText: String {
        let d = Calendar.current.date(bySettingHour: ring.hour, minute: ring.minute, second: 0, of: .now) ?? .now
        return d.formatted(date: .omitted, time: .shortened)
    }

    private var snoozesLeft: Int { max(0, (vm?.session.maxSnoozes ?? ring.session.maxSnoozes) - (vm?.session.snoozeCount ?? ring.session.snoozeCount)) }

    private var ringing: some View {
        ZStack {
            LinearGradient(colors: [WM.navy, WM.navySoft, WM.coral.opacity(0.9)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 20) {
                Spacer()
                Image(systemName: "sun.max.fill").font(.system(size: 72)).foregroundStyle(WM.amber)
                    .scaleEffect(pulse && !reduceMotion ? 1.12 : 1)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: pulse)
                Text(timeText).font(.system(size: 64, weight: .bold, design: .rounded)).foregroundStyle(.white)
                Text(ring.label.isEmpty ? "Time to wake up" : ring.label)
                    .font(.system(.title3, design: .rounded)).foregroundStyle(.white.opacity(0.85))
                Text("\(ring.session.remainingPuzzles) puzzle\(ring.session.remainingPuzzles == 1 ? "" : "s") to go")
                    .font(.system(.headline, design: .rounded)).foregroundStyle(.white.opacity(0.7))
                Spacer()
                Button("Wake up & solve") { solving = true }.buttonStyle(WMPrimaryButton())
                if snoozesLeft > 0 {
                    Button("Snooze \(Int(ring.snoozeSeconds / 60)) min (\(snoozesLeft) left)") {
                        Task { if let vm, await vm.snooze() { onClose() } }
                    }
                    .buttonStyle(WMSecondaryButton()).environment(\.colorScheme, .dark)
                }
            }
            .padding(28)
        }
        .onAppear { pulse = true }
    }

    private func build() {
        guard vm == nil, let profile = profiles.first else { return }
        vm = WakeSessionViewModel(
            session: ring.session, skill: profile.skill, mode: ring.difficulty, label: ring.label,
            snoozeSeconds: ring.snoozeSeconds, provider: env.puzzles, store: env.sessionStore,
            recorder: SwiftDataAttemptRecorder(context: context, profile: profile, kind: "alarm"),
            scheduler: env.scheduler)
    }
}
