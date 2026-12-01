import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppEnvironment.self) private var env
    @Query private var profiles: [SkillProfile]
    @Query private var alarms: [AlarmModel]
    @AppStorage("boardTheme") private var boardTheme = "sunrise"
    @AppStorage("ambientSound") private var ambient = false
    @AppStorage("haptics") private var haptics = true
    @AppStorage("routineMinutes") private var routineMinutes = 0
    @AppStorage("dailyGoal") private var dailyGoal = 3
    @State private var username = ""
    @State private var status: String?
    @State private var confirmErase = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Board") {
                    Picker("Theme", selection: $boardTheme) {
                        Text("Sunrise").tag("sunrise"); Text("Midnight").tag("midnight"); Text("High contrast").tag("highContrast")
                    }
                    BoardView(fen: "r3k3/6pp/8/1N6/8/8/5PPP/6K1 w - - 0 1", theme: .named(boardTheme), interactive: false) { _ in }
                        .frame(height: 220).listRowInsets(EdgeInsets())
                    Toggle("Haptics", isOn: $haptics)
                }
                Section("Morning") {
                    Stepper("Daily goal: \(dailyGoal) puzzles", value: $dailyGoal, in: 1...20)
                    Stepper(routineMinutes == 0 ? "Routine timer: off" : "Routine timer: \(routineMinutes) min", value: $routineMinutes, in: 0...60, step: 5)
                    Toggle("Soft background sound during puzzles", isOn: $ambient)
                }
                Section("Chess.com") {
                    TextField("Username", text: $username).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Save and refresh rating") { Task { await connect() } }.disabled(username.isEmpty)
                    if let g = profiles.first?.gameRating { Text("Game rating: \(g). Separate from your puzzle rating.").font(.caption) }
                    if let status { Text(status).font(.caption).foregroundStyle(.secondary) }
                }
                Section("About alarms") {
                    Text("WakeMate uses Apple's AlarmKit on iOS 26.1 and later, which rings through Silent mode and Focus. On older iOS it falls back to repeating notifications, which are less reliable. iOS always allows you to press Stop on a system alarm; WakeMate then sets a follow-up alarm until your puzzles are done, but it cannot force you to finish them.")
                        .font(.caption)
                }
                Section("Data") {
                    Button("Erase all data and start over", role: .destructive) { confirmErase = true }
                    Text("Puzzles: Lichess puzzle database (CC0) and hand-authored samples.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .onAppear { username = profiles.first?.chessComUsername ?? "" }
            .confirmationDialog("Erase everything?", isPresented: $confirmErase, titleVisibility: .visible) {
                Button("Erase", role: .destructive) { erase() }
            }
        }
    }

    private func connect() async {
        guard let p = profiles.first else { return }
        do {
            let s = try await env.chessCom.stats(username: username)
            p.chessComUsername = username.lowercased()
            let cat = RatingCategory(rawValue: p.preferredCategoryRaw ?? "") ?? .rapid
            p.gameRating = s.rating(for: cat) ?? RatingCategory.allCases.compactMap { s.rating(for: $0) }.first
            p.lastRatingRefresh = .now; try? context.save(); status = "Updated."
        } catch ChessComError.notFound { status = "No account with that name."
        } catch ChessComError.rateLimited { status = "Chess.com is busy. Try again shortly."
        } catch { status = "Couldn't reach Chess.com right now." }
    }

    private func erase() {
        for a in alarms { Task { try? await env.scheduler.cancel(a.id) } }
        try? context.delete(model: AlarmModel.self)
        try? context.delete(model: AttemptRecord.self)
        try? context.delete(model: WakeCompletion.self)
        try? context.delete(model: SkillProfile.self)
        try? context.save()
    }
}
