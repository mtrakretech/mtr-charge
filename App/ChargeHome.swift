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
            NavigationStack { BatteryDashboard(monitor: monitor) }
                .tabItem { Label("Battery", systemImage: "bolt.circle") }
            NavigationStack { AlertSettings(monitor: monitor) }
                .tabItem { Label("Alerts", systemImage: "bell") }
            NavigationStack { ChargeHistory(monitor: monitor) }
                .tabItem { Label("History", systemImage: "chart.xyaxis.line") }
        }
    }
}

private struct BatteryDashboard: View {
    let monitor: BatteryMonitor
    @State private var failure: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                hero
                if monitor.reading?.state.isPluggedIn == true && monitor.rules[.target].enabled {
                    panel { ChargeForecastView(monitor: monitor) }
                }
                if !monitor.canNotify {
                    panel {
                        VStack(alignment: .leading, spacing: 12) {
                            Label("Set up battery alerts", systemImage: "bell.badge")
                                .font(.headline)
                            Text("Get notified at your charge target or when it’s time to plug in.")
                                .foregroundStyle(.secondary)
                            alertPermissionButton
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                panel {
                    VStack(alignment: .leading, spacing: 12) {
                        Label("Live Activity", systemImage: "capsule.fill")
                            .font(.headline)
                        Text("See the last sampled charge on your Lock Screen and Dynamic Island. Start it while plugged in.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Button(monitor.liveActivityRunning ? "End Live Activity" : "Start Live Activity") {
                            Task {
                                do { try await monitor.toggleLiveActivity() }
                                catch { failure = error.localizedDescription }
                            }
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                        .disabled(!monitor.liveActivityRunning && monitor.reading?.state.isPluggedIn != true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                panel {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Power status", systemImage: "powerplug")
                            .font(.headline)
                        LabeledContent("Low Power Mode", value: monitor.lowPower ? "On" : "Off")
                        if let reading = monitor.reading {
                            LabeledContent("Last reading") {
                                Text(reading.time, format: .dateTime.hour().minute())
                            }
                        }
                    }
                    .font(.subheadline)
                }
            }
            .padding(16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("MTR Charge")
        .refreshable { await monitor.check(waitForBattery: true) }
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
                Text("Charge target · \(monitor.rules[.target].level)%")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.82))
            }
        }
        .foregroundStyle(.white)
        .padding(.vertical, 22)
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 30)
                .fill(LinearGradient(colors: [
                    Color(red: 0.10, green: 0.19, blue: 0.58),
                    Color(red: 0.04, green: 0.06, blue: 0.19)
                ], startPoint: .topTrailing, endPoint: .bottomLeading))
        }
        .environment(\.colorScheme, .dark)
    }

    @ViewBuilder
    private var alertPermissionButton: some View {
        if monitor.notifications == .denied {
            SystemSettingsLink(title: "Open Notification Settings")
        } else {
            Button("Enable Notifications") {
                Task {
                    do { try await monitor.requestNotifications() }
                    catch { failure = error.localizedDescription }
                }
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
        }
    }

    private func panel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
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

private struct AlertSettings: View {
    let monitor: BatteryMonitor
    @State private var failure: String?
    @State private var appliedPreset: AlertPreset?

    var body: some View {
        List {
            Section {
                LabeledContent("Permission", value: monitor.canNotify ? "Allowed" : "Off")
                if monitor.canNotify && !monitor.notificationSounds {
                    LabeledContent("Notification sounds", value: "Off in Settings")
                    SystemSettingsLink(title: "Open Notification Settings")
                } else if monitor.notifications == .denied {
                    SystemSettingsLink(title: "Open Notification Settings")
                } else if !monitor.canNotify {
                    Button("Enable Notifications") {
                        Task {
                            do { try await monitor.requestNotifications() }
                            catch { failure = error.localizedDescription }
                        }
                    }
                }
            } header: {
                Text("Notifications")
            } footer: {
                Text("Delivery and sound follow your iPhone’s Focus, Silent Mode, and notification settings.")
            }
            Section {
                ForEach(AlertPreset.allCases) { preset in
                    Button {
                        monitor.applyPreset(preset)
                        appliedPreset = preset
                    } label: {
                        LabeledContent(preset.title, value: "\(preset.low)% / \(preset.target)%")
                    }
                }
            } header: {
                Text("Quick presets")
            } footer: {
                if let appliedPreset {
                    Text("\(appliedPreset.title) applied. Sounds are unchanged. Update any matching Shortcuts thresholds.")
                } else {
                    Text("Sets and enables the low battery and charge target alerts. Your sounds and full charge alert stay as set.")
                }
            }
            ForEach(AlertKind.allCases) { kind in
                AlertRuleSection(monitor: monitor, kind: kind, failure: $failure)
            }
            Section {
                NavigationLink {
                    ShortcutSetup(monitor: monitor)
                } label: {
                    Label("Set up a Battery Level automation", systemImage: "bolt.badge.clock")
                }
                LabeledContent("Background App Refresh", value: refreshTitle)
                if let date = monitor.lastBackgroundCheck {
                    LabeledContent("Last background check") {
                        Text(date, format: .dateTime.month().day().hour().minute())
                    }
                }
            } header: {
                Text("When MTR Charge is closed")
            } footer: {
                Text("iOS decides when background checks run. For threshold alerts while the app is closed, set up a personal automation in Shortcuts.")
            }
        }
        .navigationTitle("Alerts")
        .sensoryFeedback(.selection, trigger: appliedPreset)
        .chargeError($failure)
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
            Picker("Alert tone", selection: binding(\.sound)) {
                ForEach(AlertTone.allCases) { tone in
                    Text(tone.title).tag(tone)
                }
            }
            if rule.sound.filename != nil {
                Button("Preview Tone") {
                    do { try monitor.preview(rule.sound) }
                    catch { failure = error.localizedDescription }
                }
            }
            Button("Send Test Notification") {
                Task {
                    do { try await monitor.testAlert(kind) }
                    catch { failure = error.localizedDescription }
                }
            }
            .disabled(!monitor.canNotify)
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
        Binding(get: { rule[keyPath: field] }, set: { value in
            var updated = rule
            updated[keyPath: field] = value
            monitor.setRule(updated, for: kind)
        })
    }
}

private struct ShortcutSetup: View {
    let monitor: BatteryMonitor

    var body: some View {
        List {
            Section("Automation check") {
                LabeledContent("Notifications", value: monitor.canNotify ? "Allowed" : "Off")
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
                Text("1. Enable notifications and turn on the alert you want in MTR Charge.")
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
                Text("Run the action manually in Shortcuts to verify it can reach MTR Charge. “Ran · No alert needed” is normal when the battery hasn’t reached the threshold. Test notification delivery separately from the Alerts tab.")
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
            }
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
                        Text("No samples in this period.")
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
                    Text("Battery readings")
                } footer: {
                    Text("Up to 500 readings from the last seven days, stored on this iPhone. Gaps are periods without samples.")
                }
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
