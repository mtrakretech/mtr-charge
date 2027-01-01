import ActivityKit
import AVFoundation
import BackgroundTasks
import ChargeCore
import Observation
import UIKit
import UserNotifications

@MainActor
@Observable
final class BatteryMonitor {
    static let shared = BatteryMonitor()
    static let refreshID = "work.mtrsoft.charge.refresh"

    private(set) var rules: ChargeRules
    private(set) var history: [BatteryReading]
    private(set) var reading: BatteryReading?
    private(set) var notifications: UNAuthorizationStatus = .notDetermined
    private(set) var notificationSounds = false
    private(set) var backgroundStatus: UIBackgroundRefreshStatus = .available
    private(set) var lowPower = false
    private(set) var liveActivityEnabled = false
    private(set) var liveActivityRunning = false
    private(set) var lastBackgroundCheck: Date?
    private(set) var lastShortcutCheck: ShortcutCheck?
    private(set) var healthEntries: [BatteryHealthEntry]
    private(set) var appearance: AppearanceMode
    private(set) var alarmAccess: AlarmAccess = .unsupported
    private(set) var previewingTone: AlertTone?

    @ObservationIgnored private let defaults = UserDefaults.standard
    @ObservationIgnored private let center = UNUserNotificationCenter.current()
    @ObservationIgnored private var inFlight: Set<AlertKind> = []
    @ObservationIgnored private var audio: AVAudioPlayer?
    @ObservationIgnored private var didStart = false
    @ObservationIgnored private var updatingActivity = false
    @ObservationIgnored private var activityNeedsUpdate = false
    @ObservationIgnored private var lastActivityState: ChargeActivityAttributes.ContentState?

    private init() {
        let defaults = UserDefaults.standard
        let decoder = JSONDecoder()
        rules = defaults.data(forKey: "rules").flatMap { try? decoder.decode(ChargeRules.self, from: $0) } ?? .init()
        history = defaults.data(forKey: "history").flatMap {
            try? decoder.decode([BatteryReading].self, from: $0)
        } ?? []
        lastBackgroundCheck = defaults.object(forKey: "lastBackgroundCheck") as? Date
        lastShortcutCheck = defaults.data(forKey: "lastShortcutCheck").flatMap {
            try? decoder.decode(ShortcutCheck.self, from: $0)
        }
        healthEntries = defaults.data(forKey: "healthEntries").flatMap {
            try? decoder.decode([BatteryHealthEntry].self, from: $0)
        } ?? []
        appearance = defaults.string(forKey: "appearance").flatMap { AppearanceMode(rawValue: $0) } ?? .system
    }

    func start() {
        guard !didStart else { return }
        didStart = true
        UIDevice.current.isBatteryMonitoringEnabled = true
        let names: [Notification.Name] = [
            UIDevice.batteryLevelDidChangeNotification,
            UIDevice.batteryStateDidChangeNotification,
            .NSProcessInfoPowerStateDidChange
        ]
        for name in names {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                Task { @MainActor in
                    await BatteryMonitor.shared.check()
                }
            }
        }
    }

    func refreshPermissions() async {
        let settings = await center.notificationSettings()
        notifications = settings.authorizationStatus
        notificationSounds = settings.soundSetting == .enabled
        backgroundStatus = UIApplication.shared.backgroundRefreshStatus
        liveActivityEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
        liveActivityRunning = currentActivity != nil
        alarmAccess = ChargeSystemAlarm.access
    }

    var canNotify: Bool {
        notifications == .authorized || notifications == .provisional || notifications == .ephemeral
    }

    var canRingAlarm: Bool {
        alarmAccess == .authorized
    }

    var alertsReady: Bool {
        canNotify || canRingAlarm
    }

    func enableAlerts() async {
        if #available(iOS 26.0, *) {
            _ = await ChargeSystemAlarm.requestAuthorization()
        }
        if !canNotify {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
        await refreshPermissions()
        await check()
    }

    func enableSystemAlarm() async {
        if #available(iOS 26.0, *) {
            _ = await ChargeSystemAlarm.requestAuthorization()
        }
        await refreshPermissions()
        await check()
    }

    func setAppearance(_ mode: AppearanceMode) {
        appearance = mode
        defaults.set(mode.rawValue, forKey: "appearance")
    }

    func setSoundForAll(_ sound: AlertTone) {
        stopPreview()
        for kind in AlertKind.allCases {
            var rule = rules[kind]
            rule.sound = sound
            rules[kind] = rule
        }
        saveRules()
    }

    func setRule(_ rule: AlertRule, for kind: AlertKind, refresh: Bool = true) {
        rules[kind] = rule
        saveRules()
        if refresh { Task { await check() } }
    }

    func applyPreset(_ preset: AlertPreset) {
        rules.apply(preset)
        saveRules()
        Task { await check() }
    }

    var estimate: ChargeEstimate? {
        guard let reading, rules[.target].enabled else { return nil }
        return ChargeInsights.estimate(in: history, current: reading, target: rules[.target].level)
    }

    func saveHealthEntry(_ entry: BatteryHealthEntry) {
        healthEntries.append(entry)
        healthEntries.sort { $0.date > $1.date }
        saveHealthJournal()
    }

    func removeHealthEntries(at offsets: IndexSet) {
        for index in offsets.reversed() where healthEntries.indices.contains(index) {
            healthEntries.remove(at: index)
        }
        saveHealthJournal()
    }

    private func saveHealthJournal() {
        if let data = try? JSONEncoder().encode(healthEntries) { defaults.set(data, forKey: "healthEntries") }
    }

    func clearHistory() {
        history = []
        defaults.removeObject(forKey: "history")
    }

    func scheduleRefresh() async {
        guard UIApplication.shared.backgroundRefreshStatus == .available else { return }
        let pending = await BGTaskScheduler.shared.pendingTaskRequests()
        guard !pending.contains(where: { $0.identifier == Self.refreshID }), !Task.isCancelled else { return }
        let task = BGAppRefreshTaskRequest(identifier: Self.refreshID)
        task.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try BGTaskScheduler.shared.submit(task)
        } catch {
            // Scheduling can be unavailable in the Simulator or when iOS disables refresh.
        }
    }

    func runBackgroundCheck() async -> Bool {
        await scheduleRefresh()
        let result = await check(waitForBattery: true)
        guard result != .unavailable, !Task.isCancelled else { return false }
        lastBackgroundCheck = .now
        defaults.set(lastBackgroundCheck, forKey: "lastBackgroundCheck")
        return result != .failed
    }

    enum CheckResult: String, Codable {
        case sent, noAlertNeeded, permissionRequired, unavailable, failed

        var title: String {
            switch self {
            case .sent: "Alert sent"
            case .noAlertNeeded: "Ran · No alert needed"
            case .permissionRequired: "Notifications are off"
            case .unavailable: "Battery status unavailable"
            case .failed: "Couldn’t schedule the notification"
            }
        }
    }

    func runShortcut(for kind: AlertKind) async -> CheckResult {
        let result = await check(only: kind, waitForBattery: true)
        let entry = ShortcutCheck(kind: kind, result: result, date: .now)
        lastShortcutCheck = entry
        if let data = try? JSONEncoder().encode(entry) { defaults.set(data, forKey: "lastShortcutCheck") }
        return result
    }

    @discardableResult
    func check(only requestedKind: AlertKind? = nil, waitForBattery: Bool = false) async -> CheckResult {
        start()
        lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        var current = readBattery()
        if waitForBattery {
            for _ in 0..<4 where current == nil || current?.state == .unknown {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return .unavailable }
                current = readBattery()
            }
        }
        guard let current else { return .unavailable }
        record(current)
        let kinds = requestedKind.map { [$0] } ?? AlertKind.allCases
        await refreshPermissions()
        guard !Task.isCancelled else { return .unavailable }
        var result: CheckResult = .noAlertNeeded
        for kind in kinds {
            guard let latest = reading,
                  rules.canDeliver(kind, reading: latest, fromAutomation: requestedKind != nil),
                  !inFlight.contains(kind) else {
                continue
            }
            guard alertsReady else { return .permissionRequired }
            let rule = rules[kind]
            inFlight.insert(kind)
            do {
                stopPreview()
                try await sendAlert(kind, level: latest.level, tone: rule.sound)
                rules.markDelivered(kind, rule: rule)
                if let reading { rules.rearm(for: reading) }
                saveRules()
                result = .sent
            } catch {
                if result != .sent { result = .failed }
            }
            inFlight.remove(kind)
            if Task.isCancelled { return result }
        }
        if result == .noAlertNeeded && reading?.state == .unknown { return .unavailable }
        return result
    }

    func testAlert(_ kind: AlertKind) async throws {
        await refreshPermissions()
        guard alertsReady else { throw MonitorError.notificationsDisabled }
        stopPreview()
        let rule = rules[kind]
        try await sendAlert(kind, level: rule.level, tone: rule.sound, isTest: true)
    }

    func togglePreview(_ sound: AlertTone) throws {
        if previewingTone == sound {
            stopPreview()
            return
        }
        stopPreview()
        guard let filename = sound.filename,
              let url = Bundle.main.url(forResource: filename, withExtension: nil) else { return }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [])
        try session.setActive(true)
        let player = try AVAudioPlayer(contentsOf: url)
        player.numberOfLoops = -1
        player.volume = 1
        player.prepareToPlay()
        guard player.play() else {
            try? session.setActive(false, options: .notifyOthersOnDeactivation)
            throw MonitorError.soundUnavailable
        }
        audio = player
        previewingTone = sound
    }

    func stopPreview() {
        guard audio != nil || previewingTone != nil else { return }
        audio?.stop()
        audio = nil
        previewingTone = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func toggleLiveActivity() async throws {
        if let activity = currentActivity {
            await activity.end(nil, dismissalPolicy: .immediate)
            liveActivityRunning = false
            lastActivityState = nil
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { throw MonitorError.liveDisabled }
        guard let reading, reading.state.isPluggedIn else { throw MonitorError.connectCharger }
        let state = activityState(for: reading)
        _ = try Activity.request(attributes: ChargeActivityAttributes(), content: activityContent(state))
        lastActivityState = state
        liveActivityRunning = true
    }

    private var currentActivity: Activity<ChargeActivityAttributes>? {
        Activity<ChargeActivityAttributes>.activities.first {
            $0.activityState == .active || $0.activityState == .stale
        }
    }

    private func readBattery() -> BatteryReading? {
        let device = UIDevice.current
        let raw = device.batteryLevel
        guard raw.isFinite, (0...1).contains(raw) else { return nil }
        let state: ChargeState
        switch device.batteryState {
        case .unplugged: state = .unplugged
        case .charging: state = .charging
        case .full: state = .full
        case .unknown: state = .unknown
        @unknown default: state = .unknown
        }
        return BatteryReading(level: Int((raw * 100).rounded()), state: state)
    }

    private func record(_ current: BatteryReading) {
        reading = current
        if rules.rearm(for: current) { saveRules() }
        let cutoff = current.time.addingTimeInterval(-7 * 86_400)
        let last = history.last
        if last?.level != current.level || last?.state != current.state ||
            (last.map { current.time.timeIntervalSince($0.time) >= 20 * 60 } ?? true) {
            history = Array((history.filter { $0.time >= cutoff } + [current]).suffix(500))
            if let data = try? JSONEncoder().encode(history) { defaults.set(data, forKey: "history") }
        }
        if currentActivity != nil {
            activityNeedsUpdate = true
            Task { await updateActivity() }
        }
    }

    private func saveRules() {
        if let data = try? JSONEncoder().encode(rules) { defaults.set(data, forKey: "rules") }
    }

    private func sendAlert(_ kind: AlertKind, level: Int, tone: AlertTone, isTest: Bool = false) async throws {
        if canRingAlarm && tone != .silent {
            do {
                try await ChargeSystemAlarm.ring(kind: kind, level: level, tone: tone, isTest: isTest)
                return
            } catch {
                // Fall back to a long notification if the system alarm could not be scheduled.
            }
        }
        guard canNotify else { throw MonitorError.notificationsDisabled }
        let content = UNMutableNotificationContent()
        content.title = isTest ? "\(kind.title) · Test" : kind.title
        switch kind {
        case .target: content.body = "Your iPhone has reached \(level)%."
        case .low: content.body = "Your battery is at \(level)%. Time to plug in."
        case .full: content.body = "Your iPhone is at \(level)% and ready to unplug."
        }
        if let filename = tone.filename {
            content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: filename))
        } else if tone == .system {
            content.sound = .default
        }
        content.threadIdentifier = "charge-alerts"
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        try await center.add(request)
    }

    private func activityState(for reading: BatteryReading) -> ChargeActivityAttributes.ContentState {
        let target = rules[.target]
        return .init(level: reading.level, status: reading.state.title, pluggedIn: reading.state.isPluggedIn,
                     updated: reading.time, target: target.enabled ? target.level : nil,
                     estimateMinutes: estimate?.minutes)
    }

    private func activityContent(_ state: ChargeActivityAttributes.ContentState)
        -> ActivityContent<ChargeActivityAttributes.ContentState> {
        ActivityContent(state: state, staleDate: state.updated.addingTimeInterval(15 * 60))
    }

    private func updateActivity() async {
        guard !updatingActivity else { return }
        updatingActivity = true
        defer { updatingActivity = false }
        while activityNeedsUpdate {
            activityNeedsUpdate = false
            guard let activity = currentActivity, let reading else { continue }
            let state = activityState(for: reading)
            if reading.state == .unplugged {
                await activity.end(activityContent(state), dismissalPolicy: .immediate)
                liveActivityRunning = false
                lastActivityState = nil
            } else if state.pluggedIn {
                if let last = lastActivityState, last.level == state.level, last.status == state.status,
                   last.target == state.target, last.estimateMinutes == state.estimateMinutes,
                   state.updated.timeIntervalSince(last.updated) < 5 * 60 {
                    continue
                }
                await activity.update(activityContent(state))
                lastActivityState = state
            }
        }
    }
}

struct ShortcutCheck: Codable {
    let kind: AlertKind
    let result: BatteryMonitor.CheckResult
    let date: Date
}

struct BatteryHealthEntry: Identifiable, Codable {
    let id: UUID
    let date: Date
    let capacity: Int
    let cycles: Int?
}

enum MonitorError: LocalizedError {
    case notificationsDisabled, soundUnavailable, liveDisabled, connectCharger

    var errorDescription: String? {
        switch self {
        case .notificationsDisabled: "Turn on Alerts for MTR Charge in Settings first."
        case .soundUnavailable: "This sound could not be played."
        case .liveDisabled: "Allow Live Activities for MTR Charge in Settings first."
        case .connectCharger: "Connect your iPhone to power before starting a charging Live Activity."
        }
    }
}
