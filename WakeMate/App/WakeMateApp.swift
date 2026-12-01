import SwiftUI
import SwiftData
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }
    // Pre-iOS 26 fallback alarms arrive as notifications; route them to the same ring flow.
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions {
        post(n); return [.banner, .sound]
    }
    func userNotificationCenter(_ c: UNUserNotificationCenter, didReceive r: UNNotificationResponse) async {
        post(r.notification)
    }
    private func post(_ n: UNNotification) {
        if let s = n.request.content.userInfo["alarmID"] as? String, let id = UUID(uuidString: s) { RingInbox.post(id) }
    }
}

@main
struct WakeMateApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var env = AppEnvironment()
    private let container: ModelContainer

    init() {
        // Avoids noisy first-launch CoreData errors about a missing Application Support folder.
        try? FileManager.default.createDirectory(at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
        do {
            container = try ModelContainer(for: AlarmModel.self, AttemptRecord.self, SkillProfile.self, WakeCompletion.self)
        } catch {
            fatalError("Could not create the data store: \(error)")
        }
        #if DEBUG
        if CommandLine.arguments.contains("-demoData") { DemoData.seed(into: container.mainContext) }
        #endif
    }

    var body: some Scene {
        WindowGroup { RootView().environment(env) }
            .modelContainer(container)
    }
}
