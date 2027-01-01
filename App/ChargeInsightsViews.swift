import ChargeCore
import Charts
import Foundation
import SwiftUI

struct ChargeForecastView: View {
    let monitor: BatteryMonitor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let target = monitor.rules[.target].level
        let level = monitor.reading?.level ?? 0
        let estimate = monitor.estimate
        VStack(alignment: .leading, spacing: 10) {
            Label("Charging Forecast", systemImage: "timer")
                .font(.headline)
            if level >= target {
                Text("Target reached")
                    .font(.title3.weight(.semibold))
                Text("Your charge target is \(target)%.")
                    .foregroundStyle(.secondary)
            } else if let estimate {
                Text("About \(estimate.minutes.lowerBound)–\(estimate.minutes.upperBound) min")
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("To \(target)% at the recent rate. Charging speed can change.")
                    .foregroundStyle(.secondary)
            } else {
                Text("Learning your charging pace")
                    .font(.subheadline.weight(.semibold))
                Text("An estimate appears after several consistent readings while charging.")
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: Double(min(level, target)), total: Double(target))
                .padding(.top, 3)
                .accessibilityLabel("Progress to charge target")
                .accessibilityValue("\(level) percent out of \(target) percent")
        }
        .font(.subheadline)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: estimate)
    }
}

struct ChargeSessionsView: View {
    let monitor: BatteryMonitor

    var body: some View {
        let sessions = ChargeInsights.sessions(in: monitor.history)
        List {
            if sessions.isEmpty {
                ContentUnavailableView("No Charging Sessions", systemImage: "powerplug",
                                       description: Text("Plug in and keep MTR Charge open for a few readings."))
            } else {
                Section {
                    ForEach(sessions) { session in
                        VStack(alignment: .leading, spacing: 8) {
                            ViewThatFits(in: .horizontal) {
                                HStack {
                                    levels(session)
                                    Spacer()
                                    Text(duration(session))
                                        .foregroundStyle(.secondary)
                                }
                                VStack(alignment: .leading) {
                                    levels(session)
                                    Text(duration(session)).foregroundStyle(.secondary)
                                }
                            }
                            Text(session.first.time, format: .dateTime.month().day().hour().minute())
                            Label(endLabel(session), systemImage: session.end == .gap ? "clock" : "powerplug")
                        }
                        .font(.subheadline)
                        .padding(.vertical, 5)
                        .accessibilityElement(children: .combine)
                    }
                } footer: {
                    Text("Sessions show the time and percentages MTR Charge observed. A gap in readings can split a session.")
                }
            }
        }
        .navigationTitle("Charging Sessions")
    }

    private func levels(_ session: ChargeSession) -> some View {
        Text("\(session.first.level)% → \(session.last.level)%")
            .font(.headline.monospacedDigit())
            .accessibilityLabel("From \(session.first.level) to \(session.last.level) percent")
    }

    private func duration(_ session: ChargeSession) -> String {
        guard session.duration >= 60 else { return "Under 1 min observed" }
        return Duration.seconds(session.duration).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }

    private func endLabel(_ session: ChargeSession) -> String {
        switch session.end {
        case .stillConnected: "Last seen connected"
        case .unplugged: "Unplugged"
        case .gap: "Ended at a gap in readings"
        }
    }
}

struct BatteryHealthJournal: View {
    let monitor: BatteryMonitor
    @State private var adding = false

    var body: some View {
        List {
            Section {
                Text("On iPhone, open Settings → Battery → Battery Health (or Battery Health & Charging). Record the displayed maximum capacity and cycle count if your model shows it.")
            } footer: {
                Text("These entries are manual. MTR Charge can’t read Apple’s battery-health values directly.")
            }
            if monitor.healthEntries.count > 1 {
                Section("Maximum capacity") {
                    Chart(monitor.healthEntries.reversed()) { entry in
                        PointMark(x: .value("Date", entry.date), y: .value("Maximum capacity", entry.capacity))
                            .foregroundStyle(Color.chargeAccent)
                            .symbolSize(38)
                    }
                    .chartYScale(domain: max(0, (monitor.healthEntries.map(\.capacity).min() ?? 100) - 10)...100)
                    .frame(height: 145)
                }
            }
            Section("Entries") {
                if monitor.healthEntries.isEmpty {
                    Text("No health entries yet.")
                        .foregroundStyle(.secondary)
                }
                ForEach(monitor.healthEntries) { entry in
                    LabeledContent {
                        Text("\(entry.capacity)%")
                            .monospacedDigit()
                    } label: {
                        Text(entry.date, format: .dateTime.year().month().day())
                        if let cycles = entry.cycles {
                            Text("\(cycles) cycles")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete(perform: monitor.removeHealthEntries)
            }
        }
        .navigationTitle("Battery Health")
        .toolbar {
            Button("Add Reading", systemImage: "plus") { adding = true }
        }
        .sheet(isPresented: $adding) {
            NavigationStack { BatteryHealthEntryForm(monitor: monitor) }
        }
    }
}

private struct BatteryHealthEntryForm: View {
    let monitor: BatteryMonitor
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date.now
    @State private var capacity = 100
    @State private var cycles = ""

    var body: some View {
        Form {
            DatePicker("Reading date", selection: $date, in: ...Date.now, displayedComponents: .date)
            Stepper("Maximum capacity: \(capacity)%", value: $capacity, in: 1...100)
            TextField("Cycle count (optional)", text: $cycles)
                .keyboardType(.numberPad)
        }
        .navigationTitle("New Health Reading")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    monitor.saveHealthEntry(.init(id: UUID(), date: date, capacity: capacity, cycles: Int(cycles)))
                    dismiss()
                }
                .disabled(!cycles.isEmpty && !(Int(cycles).map { $0 >= 0 } ?? false))
            }
        }
    }
}
