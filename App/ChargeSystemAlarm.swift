import ActivityKit
import AlarmKit
import ChargeCore
import Foundation
import SwiftUI

enum AlarmAccess: String {
    case unsupported, notDetermined, authorized, denied

    var title: String {
        switch self {
        case .unsupported: "Not available"
        case .notDetermined: "Not set up"
        case .authorized: "On"
        case .denied: "Off"
        }
    }
}

@available(iOS 26.0, *)
struct ChargeAlarmMetadata: AlarmMetadata {
    let kind: String
}

@MainActor
enum ChargeSystemAlarm {
    static var access: AlarmAccess {
        if #available(iOS 26.0, *) {
            return accessOnIOS26()
        }
        return .unsupported
    }

    static func requestAuthorization() async -> Bool {
        guard #available(iOS 26.0, *) else { return false }
        let manager = AlarmManager.shared
        if manager.authorizationState == .notDetermined {
            _ = try? await manager.requestAuthorization()
        }
        return manager.authorizationState == .authorized
    }

    static func ring(kind: AlertKind, level: Int, tone: AlertTone, isTest: Bool) async throws {
        guard #available(iOS 26.0, *) else { return }
        let title: String
        switch kind {
        case .target:
            title = isTest ? "Charge target test · \(level)%" : "Charge target reached · \(level)%"
        case .low:
            title = isTest ? "Low battery test · \(level)%" : "Low battery · \(level)%"
        case .full:
            title = isTest ? "Full charge test · \(level)%" : "Fully charged · \(level)%"
        }

        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: title))
        } else {
            alert = AlarmPresentation.Alert(
                title: LocalizedStringResource(stringLiteral: title),
                stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.circle")
            )
        }

        let attributes = AlarmAttributes<ChargeAlarmMetadata>(
            presentation: AlarmPresentation(alert: alert),
            metadata: ChargeAlarmMetadata(kind: kind.rawValue),
            tintColor: Color(red: 0.22, green: 0.39, blue: 0.96)
        )

        let sound: AlertConfiguration.AlertSound
        if let filename = tone.filename,
           Bundle.main.url(forResource: filename, withExtension: nil) != nil {
            sound = .named(filename)
        } else {
            sound = .default
        }

        let configuration = AlarmManager.AlarmConfiguration<ChargeAlarmMetadata>(
            countdownDuration: nil,
            schedule: .fixed(Date().addingTimeInterval(1)),
            attributes: attributes,
            stopIntent: nil,
            secondaryIntent: nil,
            sound: sound
        )
        _ = try await AlarmManager.shared.schedule(id: UUID(), configuration: configuration)
    }

    @available(iOS 26.0, *)
    private static func accessOnIOS26() -> AlarmAccess {
        switch AlarmManager.shared.authorizationState {
        case .authorized: .authorized
        case .denied: .denied
        case .notDetermined: .notDetermined
        @unknown default: .notDetermined
        }
    }
}
