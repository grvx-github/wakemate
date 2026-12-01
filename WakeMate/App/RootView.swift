import SwiftUI
import SwiftData

@MainActor @Observable
final class RingCoordinator {
    struct ActiveRing: Identifiable {
        let id = UUID()
        let alarmID: UUID
        let label: String
        let hour: Int
        let minute: Int
        let difficulty: MorningDifficulty
        let snoozeSeconds: Double
        let session: AlarmSession
    }
    var active: ActiveRing?

    func checkInbox(alarms: [AlarmModel], store: AlarmSessionStoring) {
        guard let id = RingInbox.take(), let alarm = alarms.first(where: { $0.id == id }) else { return }
        start(alarm, store: store)
    }

    func start(_ a: AlarmModel, store: AlarmSessionStoring) {
        guard active == nil else { return }
        let session: AlarmSession
        if let s = store.load(a.id), s.isFresh() {
            if s.isCompleted { return }                       // already done this morning
            session = s                                        // resume (e.g. after a snooze)
        } else {
            session = AlarmSession(alarmID: a.id, requiredPuzzles: a.puzzleCount, maxSnoozes: a.maxSnoozes)
            store.save(session)
        }
        active = ActiveRing(alarmID: a.id, label: a.label, hour: a.hour, minute: a.minute,
                            difficulty: a.morningDifficulty, snoozeSeconds: a.snoozeSeconds, session: session)
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppEnvironment.self) private var env
    @Query private var profiles: [SkillProfile]
    @Query private var alarms: [AlarmModel]
    @State private var coordinator = RingCoordinator()
    @AppStorage("initialTab") private var tab = 0      // `-initialTab 2` on launch is used for CI screenshots

    var body: some View {
        Group {
            if profiles.isEmpty { OnboardingView() } else { tabs }
        }
        .tint(WM.sunrise)
        .fullScreenCover(item: Bindable(coordinator).active) { ring in
            RingFlowView(ring: ring) { coordinator.active = nil }
        }
        .onChange(of: scenePhase) { _, phase in if phase == .active { check() } }
        .onReceive(NotificationCenter.default.publisher(for: RingInbox.didPost)) { _ in check() }
        .task {
            check()
            await RatingRefresher.refreshIfNeeded(profile: profiles.first, client: env.chessCom, context: context)
            #if DEBUG
            if CommandLine.arguments.contains("-demoRing"), let first = alarms.first {
                coordinator.start(first, store: InMemorySessionStore())
            }
            #endif
        }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            HomeView().tabItem { Label("Home", systemImage: "sun.horizon.fill") }.tag(0)
            ProgressDashboardView().tabItem { Label("Progress", systemImage: "chart.line.uptrend.xyaxis") }.tag(1)
            HistoryView().tabItem { Label("History", systemImage: "clock.arrow.circlepath") }.tag(2)
            SettingsView().tabItem { Label("Settings", systemImage: "gearshape.fill") }.tag(3)
        }
    }

    private func check() { coordinator.checkInbox(alarms: alarms, store: env.sessionStore) }
}
