import AppIntents
import ChargeCore
import Foundation

enum ShortcutAlert: String, AppEnum {
    case target, low, full

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Battery Alert"
    static let caseDisplayRepresentations: [Self: DisplayRepresentation] = [
        .target: "Charge Target", .low: "Low Battery", .full: "Full Charge"
    ]

    var alertKind: AlertKind {
        switch self {
        case .target: .target
        case .low: .low
        case .full: .full
        }
    }
}

struct RunBatteryAlert: AppIntent {
    static let title: LocalizedStringResource = "Run Battery Alert"
    static let description = IntentDescription("Check the current battery level and send the selected MTR Charge alert if it matches your settings.")
    static let openAppWhenRun = false

    @Parameter(title: "Alert", default: .target)
    var alert: ShortcutAlert

    static var parameterSummary: some ParameterSummary {
        Summary("Run \(\.$alert) alert")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let result = await BatteryMonitor.shared.check(only: alert.alertKind, waitForBattery: true)
        let message: String
        switch result {
        case .sent: message = "Alert sent."
        case .noAlertNeeded: message = "No alert needed."
        case .permissionRequired: message = "Enable MTR Charge notifications in Settings."
        case .unavailable: message = "Battery status is unavailable."
        case .failed: message = "The alert couldn't be scheduled."
        }
        return .result(value: message)
    }
}

struct ChargeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: RunBatteryAlert(), phrases: ["Check battery alert with \(.applicationName)"],
                    shortTitle: "Run Battery Alert", systemImageName: "bolt.badge.clock")
    }
}
