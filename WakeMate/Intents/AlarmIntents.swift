#if canImport(AlarmKit)
import AppIntents
import Foundation

/// "Solve puzzles" button on the system alarm: opens the app and tells it which alarm rang.
@available(iOS 26.0, *)
struct OpenPuzzlesIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Solve puzzles"
    static var openAppWhenRun = true
    @Parameter(title: "Alarm ID") var alarmID: String
    init() {}
    init(alarmID: String) { self.alarmID = alarmID }
    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarmID) { RingInbox.post(id) }
        return .result()
    }
}

/// System Stop button. iOS always lets the user stop an alarm, so unless today's puzzles
/// are already done we re-arm a follow-up 3 minutes later.
@available(iOS 26.0, *)
struct StopAlarmIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Stop alarm"
    @Parameter(title: "Alarm ID") var alarmID: String
    init() {}
    init(alarmID: String) { self.alarmID = alarmID }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: alarmID) else { return .result() }
        let store = UserDefaultsSessionStore()
        var when = Date().addingTimeInterval(180)
        if let s = store.load(id), s.isFresh() {
            if s.isCompleted { return .result() }
            var session = s
            if let d = try? session.apply(.systemStoppedWithoutCompletion) { when = d }
            store.save(session)
        }
        try? await AlarmSchedulerFactory.make().scheduleFollowUp(for: id, label: "Finish your puzzles", at: when)
        return .result()
    }
}
#endif
