import BackgroundTasks
import ChargeCore
import SwiftUI
import UserNotifications

extension AppearanceMode {
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

@main
struct MTRChargeApp: App {
    @UIApplicationDelegateAdaptor(ChargeAppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var scenePhase
    @State private var monitor = BatteryMonitor.shared

    var body: some Scene {
        WindowGroup {
            ChargeHome(monitor: monitor)
                .tint(.chargeAccent)
                .preferredColorScheme(monitor.appearance.colorScheme)
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active {
                        Task {
                            await monitor.refreshPermissions()
                            await monitor.check(waitForBattery: true)
                        }
                    } else if phase == .background {
                        monitor.stopPreview()
                        Task { await monitor.scheduleRefresh() }
                    }
                }
        }
    }
}

final class ChargeAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        BGTaskScheduler.shared.register(forTaskWithIdentifier: BatteryMonitor.refreshID, using: .main) { task in
            Task { @MainActor in
                let check = Task { await BatteryMonitor.shared.runBackgroundCheck() }
                task.expirationHandler = { check.cancel() }
                let completed = await check.value
                task.setTaskCompleted(success: completed && !check.isCancelled)
            }
        }
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                           willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
