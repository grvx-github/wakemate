import Foundation

/// Hand-off between the system alarm (App Intents / notifications) and the app UI.
public enum RingInbox {
    private static var defaults: UserDefaults { UserDefaults(suiteName: "group.com.wakemate.app") ?? .standard }
    private static let key = "pendingRingAlarmID"
    public static let didPost = Notification.Name("WakeMate.RingInbox.didPost")

    public static func post(_ id: UUID) {
        defaults.set(id.uuidString, forKey: key)
        NotificationCenter.default.post(name: didPost, object: nil)
    }
    public static func take() -> UUID? {
        guard let s = defaults.string(forKey: key) else { return nil }
        defaults.removeObject(forKey: key)
        return UUID(uuidString: s)
    }
}

/// Remembers follow-up alarm ids so they can be cancelled when the puzzles are done.
public enum FollowUpLedger {
    private static var defaults: UserDefaults { UserDefaults(suiteName: "group.com.wakemate.app") ?? .standard }
    private static func key(_ a: UUID) -> String { "followUps.\(a.uuidString)" }
    public static func add(_ followUp: UUID, for alarm: UUID) {
        var ids = defaults.stringArray(forKey: key(alarm)) ?? []
        ids.append(followUp.uuidString)
        defaults.set(ids, forKey: key(alarm))
    }
    public static func take(for alarm: UUID) -> [UUID] {
        let ids = (defaults.stringArray(forKey: key(alarm)) ?? []).compactMap(UUID.init(uuidString:))
        defaults.removeObject(forKey: key(alarm))
        return ids
    }
}
