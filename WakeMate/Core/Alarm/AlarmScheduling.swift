import Foundation
import UserNotifications
#if canImport(AlarmKit)
import AlarmKit
import AppIntents
import SwiftUI
#endif

public struct AlarmRequest: Sendable {
    public let id: UUID
    public let label: String
    public let hour: Int
    public let minute: Int
    public let weekdays: [Locale.Weekday]   // empty = one-time
    public let snoozeSeconds: TimeInterval
    public init(id: UUID, label: String, hour: Int, minute: Int,
                weekdays: [Locale.Weekday], snoozeSeconds: TimeInterval) {
        self.id = id; self.label = label; self.hour = hour; self.minute = minute
        self.weekdays = weekdays; self.snoozeSeconds = snoozeSeconds
    }
}

public protocol AlarmScheduling: Sendable {
    func requestAuthorization() async throws -> Bool
    func schedule(_ request: AlarmRequest) async throws
    func scheduleFollowUp(for id: UUID, label: String, at date: Date) async throws
    func cancel(_ id: UUID) async throws
    /// Cancels follow-up alarms (created after Stop/snooze) once the puzzles are done.
    func cancelFollowUps(for id: UUID) async throws
    /// Silences the alert that is ringing right now without removing the schedule.
    func stopRinging(for id: UUID) async throws
}

public extension AlarmScheduling {
    func cancelFollowUps(for id: UUID) async throws {}
    func stopRinging(for id: UUID) async throws {}
}

public enum AlarmSchedulerFactory {
    public static func make() -> AlarmScheduling {
        #if canImport(AlarmKit)
        if #available(iOS 26.1, *) { return AlarmKitScheduler() }
        #endif
        return NotificationAlarmScheduler()
    }
}

#if canImport(AlarmKit)
@available(iOS 26.1, *)
nonisolated struct WakeMateAlarmMetadata: AlarmMetadata {
    var alarmID: UUID
    var label: String
}

/// iOS 26.1+: system-level alarm that rings through Silent mode and Focus.
/// Written against Apple's AlarmKit docs; compile in Xcode 26+ and adjust if signatures shift.
@available(iOS 26.1, *)
public struct AlarmKitScheduler: AlarmScheduling {
    public init() {}

    public func requestAuthorization() async throws -> Bool {
        try await AlarmManager.shared.requestAuthorization() == .authorized
    }

    private func attributes(id: UUID, label: String) -> AlarmAttributes<WakeMateAlarmMetadata> {
        let open = AlarmButton(text: "Solve puzzles", textColor: .white, systemImageName: "puzzlepiece.fill")
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: label.isEmpty ? "Wake up" : label),
            secondaryButton: open, secondaryButtonBehavior: .custom)
        return AlarmAttributes(presentation: AlarmPresentation(alert: alert),
                               metadata: WakeMateAlarmMetadata(alarmID: id, label: label),
                               tintColor: .orange)
    }

    public func schedule(_ r: AlarmRequest) async throws {
        let time = Alarm.Schedule.Relative.Time(hour: r.hour, minute: r.minute)
        let repeats: Alarm.Schedule.Relative.Recurrence = r.weekdays.isEmpty ? .never : .weekly(r.weekdays)
        let config = AlarmManager.AlarmConfiguration<WakeMateAlarmMetadata>.alarm(
            schedule: .relative(.init(time: time, repeats: repeats)),
            attributes: attributes(id: r.id, label: r.label),
            stopIntent: StopAlarmIntent(alarmID: r.id.uuidString),
            secondaryIntent: OpenPuzzlesIntent(alarmID: r.id.uuidString))
        _ = try await AlarmManager.shared.schedule(id: r.id, configuration: config)
    }

    /// Used after a system Stop without completed puzzles, and for snooze.
    public func scheduleFollowUp(for id: UUID, label: String, at date: Date) async throws {
        let config = AlarmManager.AlarmConfiguration<WakeMateAlarmMetadata>.alarm(
            schedule: .fixed(date),
            attributes: attributes(id: id, label: label),
            stopIntent: StopAlarmIntent(alarmID: id.uuidString),
            secondaryIntent: OpenPuzzlesIntent(alarmID: id.uuidString))
        let followUpID = UUID()
        FollowUpLedger.add(followUpID, for: id)
        _ = try await AlarmManager.shared.schedule(id: followUpID, configuration: config)
    }

    public func cancel(_ id: UUID) async throws { try AlarmManager.shared.cancel(id: id) }

    public func cancelFollowUps(for id: UUID) async throws {
        for fid in FollowUpLedger.take(for: id) { try? AlarmManager.shared.cancel(id: fid) }
    }

    public func stopRinging(for id: UUID) async throws { try? AlarmManager.shared.stop(id: id) }
}
#endif

/// iOS < 26 fallback. Limits: notification sounds cap at 30 s, can't ring through Silent
/// mode, and Focus can suppress them unless Time Sensitive is granted. We chain repeats.
public struct NotificationAlarmScheduler: AlarmScheduling {
    public init() {}
    private var center: UNUserNotificationCenter { .current() }

    public func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: [.alert, .sound, .timeSensitive])
    }

    public func schedule(_ r: AlarmRequest) async throws {
        let days: [Int?] = r.weekdays.isEmpty ? [nil] : r.weekdays.map { Self.weekdayNumber($0) }
        for day in days {
            for repeatIndex in 0..<8 {                      // 8 nudges, 1 min apart
                var c = DateComponents(hour: r.hour, minute: (r.minute + repeatIndex) % 60)
                if repeatIndex + r.minute >= 60 { c.hour = (r.hour + 1) % 24 }
                if let day { c.weekday = day }
                let content = UNMutableNotificationContent()
                content.title = r.label.isEmpty ? "Wake up" : r.label
                content.body = "Solve your puzzles to dismiss."
                content.sound = .default
                content.interruptionLevel = .timeSensitive
                content.userInfo = ["alarmID": r.id.uuidString]
                let trigger = UNCalendarNotificationTrigger(dateMatching: c, repeats: !r.weekdays.isEmpty)
                try await center.add(UNNotificationRequest(
                    identifier: "\(r.id)-\(day ?? 0)-\(repeatIndex)", content: content, trigger: trigger))
            }
        }
    }

    public func scheduleFollowUp(for id: UUID, label: String, at date: Date) async throws {
        let content = UNMutableNotificationContent()
        content.title = label.isEmpty ? "Wake up" : label
        content.sound = .default
        content.interruptionLevel = .timeSensitive
        content.userInfo = ["alarmID": id.uuidString]
        let t = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        try await center.add(UNNotificationRequest(identifier: "\(id)-followup", content: content, trigger: t))
    }

    public func cancel(_ id: UUID) async throws {
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(id.uuidString) }
        center.removePendingNotificationRequests(withIdentifiers: pending)
    }

    public func cancelFollowUps(for id: UUID) async throws {
        center.removePendingNotificationRequests(withIdentifiers: ["\(id)-followup"])
    }

    private static func weekdayNumber(_ d: Locale.Weekday) -> Int {
        switch d {
        case .sunday: return 1
        case .monday: return 2
        case .tuesday: return 3
        case .wednesday: return 4
        case .thursday: return 5
        case .friday: return 6
        case .saturday: return 7
        @unknown default: return 2
        }
    }
}
