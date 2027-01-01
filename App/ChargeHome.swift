import ChargeCore
import Charts
import SwiftUI

extension Color {
    static let chargeAccent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.62, green: 0.72, blue: 1, alpha: 1)
            : UIColor(red: 0.12, green: 0.25, blue: 0.88, alpha: 1)
    })
}

struct ChargeHome: View {
    let monitor: BatteryMonitor

    var body: some View {
        TabView {
            NavigationStack { ChargeDashboard(monitor: monitor) }
                .tabItem { Label("Home", systemImage: "house.fill") }
            NavigationStack { ChargeHistory(monitor: monitor) }
                .tabItem { Label("History", systemImage: "chart.xyaxis.line") }
            NavigationStack { ChargeSettings(monitor: monitor) }
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
        }
    }
}

private struct ChargeDashboard: View {
    let monitor: BatteryMonitor
    @State private var failure: String?
    @State private var appliedPreset: AlertPreset?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                hero
                if monitor.alertsReady {
                    statusPanel
                } else {
                    setupPanel
                }
                if monitor.reading?.state.isPluggedIn == true && monitor.rules[.target].enabled {
                    ChargeForecastView(monitor: monitor)
                        .chargePanel()
                }
                targetPanel
                secondaryAlertsPanel
                soundPanel
                testButton
                if monitor.liveActivityRunning || monitor.reading?.state.isPluggedIn == true {
                    liveActivityPanel
                }
            }
            .padding(16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("MTR Charge")
        .refreshable { await monitor.check(waitForBattery: true) }
        .onDisappear { monitor.stopPreview() }
        .sensoryFeedback(.selection, trigger: appliedPreset)
        .chargeError($failure)
    }

    private var hero: some View {
        VStack(spacing: 16) {
            Text("BATTERY STATUS")
                .font(.caption.weight(.bold))
                .tracking(3)
            ChargeDial(level: monitor.reading?.level)
            Label(monitor.reading?.state.title ?? "Reading unavailable",
                  systemImage: monitor.reading?.state.isPluggedIn == true ? "bolt.fill" : "battery.50percent")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .chargeGlass()
            if monitor.rules[.target].enabled {
                Text("Charge alarm · \(monitor.rules[.target].level)%")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.86))
            } else {
                Text("Charge alarm is off")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.72))
            }
        }
        .foregroundStyle(.white)
        .padding(.vertical, 22)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(LinearGradient(colors: [
                    Color(red: 0.10, green: 0.19, blue: 0.58),
                    Color(red: 0.04, green: 0.06, blue: 0.19)
                ], startPoint: .topTrailing, endPoint: .bottomLeading))
        }
        .environment(\.colorScheme, .dark)
    }

    private var setupPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Turn on battery alarms", systemImage: "bell.badge.fill")
                .font(.title3.weight(.bold))
            Text("One tap turns on your charge target, low battery, and full charge alarms.")
                .foregroundStyle(.secondary)
            Button {
                Task { await monitor.enableAlerts() }
            } label: {
                Label("Turn On Alerts", systemImage: "checkmark.circle.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            if permissionsDenied {
                SystemSettingsLink(title: "Open iPhone Settings")
            }
        }
        .chargePanel()
    }

    private var statusPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.title2)
                    .foregroundStyle(.green)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Battery alerts are on")
                        .font(.headline)
                    Text(statusDetail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            if monitor.alarmAccess == .notDetermined {
                Divider()
                Text("Turn on iPhone Alarm to ring like the Clock app until you stop it, even in Silent or Focus.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button {
                    Task { await monitor.enableSystemAlarm() }
                } label: {
                    Label("Set Up iPhone Alarm", systemImage: "alarm.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 2)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
            if monitor.canNotify && monitor.alarmAccess == .denied {
                SystemSettingsLink(title: "Allow iPhone Alarms in Settings")
            }
        }
        .chargePanel()
    }

    private var targetPanel: some View {
        let low = monitor.rules[.low].level
        let target = monitor.rules[.target]
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Charge alarm", systemImage: "bolt.badge.clock.fill")
                    .font(.headline)
                Spacer()
                Toggle("Charge alarm", isOn: ruleBinding(\.enabled, kind: .target))
                    .labelsHidden()
            }
            Text("Alert me when charging reaches")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(spacing: 18) {
                stepButton("minus", label: "Decrease charge target", disabled: !target.enabled || target.level <= low + 1) {
                    adjustTarget(by: -1)
                }
                Spacer()
                VStack(spacing: 0) {
                    Text("\(target.level)%")
                        .font(.system(size: 58, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(target.sound.title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                Spacer()
                stepButton("plus", label: "Increase charge target", disabled: !target.enabled || target.level >= 99) {
                    adjustTarget(by: 1)
                }
            }
            .opacity(target.enabled ? 1 : 0.45)
            .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: target.level)
            Slider(
                value: targetSliderBinding,
                in: Double(low + 1)...99,
                step: 1,
                onEditingChanged: { editing in
                    if !editing { Task { await monitor.check() } }
                }
            )
            .tint(.chargeAccent)
            .disabled(!target.enabled)
            .accessibilityLabel("Charge target")
            .accessibilityValue("\(target.level) percent")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Text("Quick presets")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    ForEach(AlertPreset.allCases) { preset in
                        Button(preset.title) {
                            monitor.applyPreset(preset)
                            appliedPreset = preset
                        }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .controlSize(.small)
                    }
                }
            }
        }
        .chargePanel()
    }

    private var secondaryAlertsPanel: some View {
        let low = monitor.rules[.low]
        let full = monitor.rules[.full]
        return VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Low battery alarm", systemImage: "battery.25percent")
                        .font(.headline)
                    Spacer()
                    Toggle("Low battery alarm", isOn: ruleBinding(\.enabled, kind: .low))
                        .labelsHidden()
                }
                Text("Alert me when battery is low while unplugged.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                if low.enabled {
                    Stepper(value: ruleBinding(\.level, kind: .low), in: 1...(monitor.rules[.target].level - 1)) {
                        HStack {
                            Text("Alert at")
                            Spacer()
                            Text("\(low.level)% or lower")
                                .font(.headline.monospacedDigit())
                        }
                    }
                }
            }
            Divider()
            HStack {
                Label("Full charge alarm", systemImage: "battery.100percent.bolt")
                    .font(.headline)
                Spacer()
                Toggle("Full charge alarm", isOn: ruleBinding(\.enabled, kind: .full))
                    .labelsHidden()
            }
            if full.enabled {
                Text("Alerts when charging reaches 100%.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .chargePanel()
    }

    private var soundPanel: some View {
        let tone = monitor.rules[.target].sound
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Alarm sound", systemImage: "speaker.wave.3.fill")
                    .font(.headline)
                Spacer()
                Picker("Alarm sound", selection: allSoundBinding) {
                    ForEach(AlertTone.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
            if tone.filename != nil {
                Button {
                    do { try monitor.togglePreview(tone) }
                    catch { failure = error.localizedDescription }
                } label: {
                    Label(monitor.previewingTone == tone ? "Stop Sound" : "Play Long Preview",
                          systemImage: monitor.previewingTone == tone ? "stop.fill" : "play.fill")
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
            }
            Text(soundNote)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .chargePanel()
    }

    private var testButton: some View {
        Button {
            Task {
                do { try await monitor.testAlert(.target) }
                catch { failure = error.localizedDescription }
            }
        } label: {
            Label("Test Alarm", systemImage: "bell.badge.fill")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(!monitor.alertsReady)
    }

    private var liveActivityPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Lock Screen Card", systemImage: "capsule.fill")
                .font(.headline)
            Text("See the last sampled charge on your Lock Screen and Dynamic Island.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button(monitor.liveActivityRunning ? "End Lock Screen Card" : "Show on Lock Screen") {
                Task {
                    do { try await monitor.toggleLiveActivity() }
                    catch { failure = error.localizedDescription }
                }
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .disabled(!monitor.liveActivityRunning && monitor.reading?.state.isPluggedIn != true)
        }
        .chargePanel()
    }

    private var permissionsDenied: Bool {
        monitor.notifications == .denied || monitor.alarmAccess == .denied
    }

    private var statusDetail: String {
        if monitor.canRingAlarm {
            return "iPhone Alarm rings until you stop it, even in Silent or Focus."
        }
        if monitor.canNotify {
            if monitor.alarmAccess == .notDetermined {
                return "Notifications work now. Turn on iPhone Alarm below to ring until stopped."
            }
            return "Long notification sounds play once for up to 29 seconds."
        }
        return ""
    }

    private var soundNote: String {
        let shared = "Changes all three alerts. "
        if monitor.canRingAlarm {
            return shared + "The iPhone alarm rings until you stop it, even in Silent or Focus."
        }
        if monitor.alarmAccess == .denied {
            return shared + "Long notification sounds play up to 29 seconds. Allow iPhone Alarms in Settings to ring until stopped."
        }
        if monitor.alarmAccess == .unsupported {
            return shared + "Long notification sounds play for up to 29 seconds."
        }
        return shared + "Long notification sounds play up to 29 seconds. Turn on Alerts to ring like an iPhone alarm."
    }

    private var allSoundBinding: Binding<AlertTone> {
        Binding(
            get: { monitor.rules[.target].sound },
            set: { monitor.setSoundForAll($0) }
        )
    }

    private var targetSliderBinding: Binding<Double> {
        Binding(
            get: { Double(monitor.rules[.target].level) },
            set: { value in
                var rule = monitor.rules[.target]
                rule.level = Int(value.rounded())
                monitor.setRule(rule, for: .target, refresh: false)
            }
        )
    }

    private func ruleBinding<Value>(_ field: WritableKeyPath<AlertRule, Value>,
                                     kind: AlertKind) -> Binding<Value> {
        Binding(
            get: { monitor.rules[kind][keyPath: field] },
            set: { value in
                var rule = monitor.rules[kind]
                rule[keyPath: field] = value
                monitor.setRule(rule, for: kind)
            }
        )
    }

    private func adjustTarget(by delta: Int) {
        var rule = monitor.rules[.target]
        rule.level += delta
        monitor.setRule(rule, for: .target)
    }

    private func stepButton(_ systemName: String, label: String, disabled: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.title3.weight(.bold))
                .frame(width: 52, height: 52)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.circle)
        .disabled(disabled)
        .accessibilityLabel(label)
    }
}

private struct ChargeDial: View {
    let level: Int?
    @ScaledMetric(relativeTo: .largeTitle) private var width = 206.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().fill(.white.opacity(0.04))
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = size.width * 0.46
                var bright = Path()
                var dim = Path()
                for tick in 0..<60 {
                    let angle = Double(tick) * .pi / 30 - .pi / 2
                    let inner = radius - (tick.isMultiple(of: 5) ? 9 : 5)
                    let start = CGPoint(x: center.x + inner * cos(angle), y: center.y + inner * sin(angle))
                    let end = CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
                    if Double(tick) < Double(level ?? 0) * 0.60 {
                        bright.move(to: start)
                        bright.addLine(to: end)
                    } else {
                        dim.move(to: start)
                        dim.addLine(to: end)
                    }
                }
                let style = StrokeStyle(lineWidth: 2, lineCap: .round)
                context.stroke(dim, with: .color(.white.opacity(0.22)), style: style)
                context.stroke(bright, with: .color(Color(red: 0.53, green: 0.91, blue: 1)), style: style)
            }
            VStack(spacing: 4) {
                Image(systemName: "bolt.fill")
                    .foregroundStyle(.white.opacity(0.78))
                Text(level.map { "\($0)%" } ?? "—")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        }
        .frame(maxWidth: min(width, 258))
        .aspectRatio(1, contentMode: .fit)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: level)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Battery level")
        .accessibilityValue(level.map { "\($0) percent" } ?? "Unavailable")
    }
}

private struct ChargeSettings: View {
    let monitor: BatteryMonitor
    @State private var failure: String?

    var body: some View {
        List {
            Section {
                Picker("Appearance", selection: appearanceBinding) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Appearance")
            } footer: {
                Text("Auto follows your iPhone’s Light or Dark appearance.")
            }

            Section {
                LabeledContent("Alerts", value: alertsStatus)
                if showsSystemAlarmSupport {
                    LabeledContent("iPhone Alarm", value: monitor.alarmAccess.title)
                }
                if monitor.alarmAccess == .notDetermined {
                    Button {
                        Task { await monitor.enableSystemAlarm() }
                    } label: {
                        Label("Set Up iPhone Alarm", systemImage: "alarm.fill")
                    }
                }
                if !monitor.alertsReady {
                    Button("Turn On Alerts") {
                        Task { await monitor.enableAlerts() }
                    }
                }
                if monitor.canNotify && !monitor.notificationSounds {
                    LabeledContent("Notification Sounds", value: "Off in Settings")
                }
                if monitor.notifications == .denied || monitor.alarmAccess == .denied ||
                    (monitor.canNotify && !monitor.notificationSounds) {
                    SystemSettingsLink(title: "Open iPhone Settings")
                }
                NavigationLink {
                    AlertCustomizationView(monitor: monitor)
                } label: {
                    Label("Customize Each Alert", systemImage: "slider.horizontal.3")
                }
            } header: {
                Text("Battery Alerts")
            } footer: {
                Text(alertsFooter)
            }

            Section {
                NavigationLink {
                    ShortcutSetup(monitor: monitor)
                } label: {
                    Label("Shortcuts Automation", systemImage: "bolt.badge.clock")
                }
                LabeledContent("Background App Refresh", value: refreshTitle)
                if monitor.backgroundStatus != .available {
                    SystemSettingsLink(title: "Turn On Background App Refresh")
                }
                if let date = monitor.lastBackgroundCheck {
                    LabeledContent("Last Background Check") {
                        Text(date, format: .dateTime.month().day().hour().minute())
                    }
                }
            } header: {
                Text("When MTR Charge Is Closed")
            } footer: {
                Text("For reliable alerts while MTR Charge is closed, turn on Background App Refresh and add a personal Battery Level automation in Shortcuts. iOS decides when background checks run on its own.")
            }

            Section("Power Status") {
                LabeledContent("Low Power Mode", value: monitor.lowPower ? "On" : "Off")
                if let reading = monitor.reading {
                    LabeledContent("Last Reading") {
                        Text(reading.time, format: .dateTime.hour().minute())
                    }
                }
            }

            Section("Privacy") {
                Text("Your battery readings, settings, and journal stay on this iPhone. No account, ads, or tracking.")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Settings")
        .onDisappear { monitor.stopPreview() }
        .chargeError($failure)
    }

    private var appearanceBinding: Binding<AppearanceMode> {
        Binding(
            get: { monitor.appearance },
            set: { monitor.setAppearance($0) }
        )
    }

    private var showsSystemAlarmSupport: Bool {
        if #available(iOS 26.0, *) { return true }
        return false
    }

    private var alertsStatus: String {
        if monitor.canRingAlarm { return "On · iPhone Alarm" }
        if monitor.canNotify { return "On · Notifications" }
        return "Off"
    }

    private var alertsFooter: String {
        if monitor.canRingAlarm {
            return "iPhone Alarms ring like the Clock app and stay loud until you stop them."
        }
        if monitor.alarmAccess == .denied {
            return "Notifications work now. Allow iPhone Alarms in Settings to ring until stopped."
        }
        if monitor.alarmAccess == .notDetermined {
            return "Notifications work now. Tap Set Up iPhone Alarm above so alerts ring like the Clock app until stopped."
        }
        return "On iOS 26 or later, iPhone Alarms ring until stopped. Older versions use long notification sounds."
    }

    private var refreshTitle: String {
        switch monitor.backgroundStatus {
        case .available: "Available"
        case .denied: "Off"
        case .restricted: "Restricted"
        @unknown default: "Unavailable"
        }
    }
}

private struct AlertCustomizationView: View {
    let monitor: BatteryMonitor
    @State private var failure: String?

    var body: some View {
        List {
            ForEach(AlertKind.allCases) { kind in
                AlertRuleSection(monitor: monitor, kind: kind, failure: $failure)
            }
            Section {
                Text("Each alert can use its own sound. You can also change all three sounds together from Home.")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Customize Alerts")
        .onDisappear { monitor.stopPreview() }
        .chargeError($failure)
    }
}

private struct AlertRuleSection: View {
    let monitor: BatteryMonitor
    let kind: AlertKind
    @Binding var failure: String?

    var body: some View {
        Section {
            Toggle("Enable alert", isOn: binding(\.enabled))
                .accessibilityLabel("Enable \(kind.title)")
            if kind != .full {
                Stepper(value: binding(\.level), in: bounds) {
                    LabeledContent("Battery level", value: "\(rule.level)%")
                }
            } else {
                LabeledContent("Battery level", value: "100%")
            }
            Picker("Alarm sound", selection: binding(\.sound)) {
                ForEach(AlertTone.allCases) { tone in
                    Text(tone.title).tag(tone)
                }
            }
            if rule.sound.filename != nil {
                Button(monitor.previewingTone == rule.sound ? "Stop Sound" : "Play Long Preview") {
                    do { try monitor.togglePreview(rule.sound) }
                    catch { failure = error.localizedDescription }
                }
            }
            Button("Test This Alarm") {
                Task {
                    do { try await monitor.testAlert(kind) }
                    catch { failure = error.localizedDescription }
                }
            }
            .disabled(!monitor.alertsReady)
        } header: {
            Label(kind.title, systemImage: kind.icon)
        }
    }

    private var rule: AlertRule { monitor.rules[kind] }

    private var bounds: ClosedRange<Int> {
        switch kind {
        case .target: (monitor.rules[.low].level + 1)...kind.range.upperBound
        case .low: kind.range.lowerBound...(monitor.rules[.target].level - 1)
        case .full: kind.range
        }
    }

    private func binding<Value>(_ field: WritableKeyPath<AlertRule, Value>) -> Binding<Value> {
        Binding(
            get: { monitor.rules[kind][keyPath: field] },
            set: { value in
                var updated = monitor.rules[kind]
                updated[keyPath: field] = value
                monitor.setRule(updated, for: kind)
            }
        )
    }
}

private struct ShortcutSetup: View {
    let monitor: BatteryMonitor

    var body: some View {
        List {
            Section("Automation check") {
                LabeledContent("Alerts", value: monitor.alertsReady ? "On" : "Off")
                if let check = monitor.lastShortcutCheck {
                    LabeledContent("Last action", value: check.kind.title)
                    LabeledContent("Last result", value: check.result.title)
                    LabeledContent("Checked") {
                        Text(check.date, format: .dateTime.month().day().hour().minute())
                    }
                } else {
                    Text("No Shortcuts action recorded yet.")
                        .foregroundStyle(.secondary)
                }
            }
            Section("On your iPhone") {
                Text("1. Turn on Alerts and the alert you want in MTR Charge.")
                Text("2. In Shortcuts, go to Automation → New Automation → Battery Level.")
                Text("3. Set the percentage shown below. Select Equals and choose Run Immediately.")
                Text("4. Add MTR Charge’s Run Battery Alert action. Set Alert to the matching rule, then save.")
            }
            Section("Current thresholds") {
                ForEach(AlertKind.allCases) { kind in
                    let rule = monitor.rules[kind]
                    LabeledContent(kind.title, value: rule.enabled ? "\(rule.level)%" : "Off")
                }
            }
            Section {
                Text("Run the action manually in Shortcuts to verify it can reach MTR Charge. “Ran · No alert needed” is normal when the battery hasn’t reached the threshold. Test notification delivery separately from Home or Customize Alerts.")
                Text("Create one automation per alert. If you change a percentage here, also change it in Shortcuts.")
            }
        }
        .navigationTitle("Shortcuts Setup")
    }
}

private struct ChargeHistory: View {
    let monitor: BatteryMonitor
    @State private var confirmClear = false
    @State private var range: HistoryRange = .week

    private enum HistoryRange: String, CaseIterable {
        case day = "24 hours"
        case week = "7 days"

        var seconds: TimeInterval { self == .day ? 86_400 : 7 * 86_400 }
    }

    private var samples: [BatteryReading] {
        let cutoff = Date().addingTimeInterval(-range.seconds)
        return monitor.history.filter { $0.time >= cutoff }
    }

    var body: some View {
        List {
            if monitor.history.isEmpty {
                ContentUnavailableView("No Battery Readings", systemImage: "chart.xyaxis.line",
                                       description: Text("Readings appear here as MTR Charge checks your battery."))
            } else {
                Section {
                    Picker("Period", selection: $range) {
                        ForEach(HistoryRange.allCases, id: \.self) { range in
                            Text(range.rawValue).tag(range)
                        }
                    }
                    .pickerStyle(.segmented)
                    if samples.isEmpty {
                        Text("No readings in this period.")
                            .foregroundStyle(.secondary)
                    } else {
                        Chart(samples) { sample in
                            PointMark(x: .value("Sampled", sample.time), y: .value("Charge", sample.level))
                                .foregroundStyle(sample.state.isPluggedIn ? Color.teal : Color.chargeAccent)
                                .symbolSize(24)
                        }
                        .chartYScale(domain: 0...100)
                        .frame(height: 172)
                        .accessibilityLabel("Observed battery percentages over time")
                        Label("Charging or charged", systemImage: "circle.fill").foregroundStyle(.teal)
                            .font(.caption)
                    }
                } header: {
                    Text("Battery Readings")
                } footer: {
                    Text("Up to 500 readings from the last seven days, stored on this iPhone. Gaps are periods without readings.")
                }
            }

            Section {
                NavigationLink {
                    ChargeSessionsView(monitor: monitor)
                } label: {
                    Label("Charging Sessions", systemImage: "powerplug")
                }
                NavigationLink {
                    BatteryHealthJournal(monitor: monitor)
                } label: {
                    Label("Battery Health Journal", systemImage: "heart.text.square")
                }
            } header: {
                Text("Details")
            }

            if !monitor.history.isEmpty {
                Section("Recent") {
                    ForEach(monitor.history.suffix(30).reversed()) { sample in
                        LabeledContent {
                            Text("\(sample.level)%")
                                .monospacedDigit()
                        } label: {
                            Text(sample.state.title)
                            Text(sample.time, format: .dateTime.month().day().hour().minute())
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    Button("Clear Battery History", role: .destructive) { confirmClear = true }
                }
            }
        }
        .navigationTitle("History")
        .confirmationDialog("Clear stored battery readings?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear History", role: .destructive) { monitor.clearHistory() }
        } message: {
            Text("This also clears the readings used for Charging Sessions. Your manual Battery Health Journal is kept.")
        }
    }
}

private struct SystemSettingsLink: View {
    let title: String
    @Environment(\.openURL) private var openURL

    var body: some View {
        Button(title) {
            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        }
    }
}

private extension View {
    @ViewBuilder
    func chargeGlass() -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular, in: Capsule())
        } else {
            background(.ultraThinMaterial, in: Capsule())
        }
    }

    func chargePanel() -> some View {
        self
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(Color.primary.opacity(0.06), lineWidth: 1)
            }
    }

    func chargeError(_ error: Binding<String?>) -> some View {
        alert("MTR Charge", isPresented: Binding(
            get: { error.wrappedValue != nil },
            set: { if !$0 { error.wrappedValue = nil } }
        )) {
            Button("OK", role: .cancel) { error.wrappedValue = nil }
        } message: {
            Text(error.wrappedValue ?? "")
        }
    }
}
