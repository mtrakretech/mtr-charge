import Foundation

public enum ChargeState: String, Codable, Sendable {
    case unplugged, charging, full, unknown

    public var isPluggedIn: Bool { self == .charging || self == .full }

    public var title: String {
        switch self {
        case .unplugged: "On battery"
        case .charging: "Charging"
        case .full: "Connected · Charged"
        case .unknown: "Power state unavailable"
        }
    }
}

public struct BatteryReading: Codable, Identifiable, Sendable {
    public var id: Date { time }
    public let time: Date
    public let level: Int
    public let state: ChargeState

    public init?(level: Int, state: ChargeState, time: Date = Date()) {
        guard (0...100).contains(level) else { return nil }
        self.time = time
        self.level = level
        self.state = state
    }
}

public enum AlertKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case target, low, full

    public var id: Self { self }
    public var range: ClosedRange<Int> {
        switch self {
        case .target: 2...99
        case .low: 1...98
        case .full: 100...100
        }
    }

    public var title: String {
        switch self {
        case .target: "Charge target"
        case .low: "Low battery"
        case .full: "Full charge"
        }
    }

    public var icon: String {
        switch self {
        case .target: "bolt.circle.fill"
        case .low: "battery.25percent"
        case .full: "checkmark.circle.fill"
        }
    }

    public var defaultRule: AlertRule {
        switch self {
        case .target: AlertRule(enabled: true, level: 80, sound: .rise)
        case .low: AlertRule(enabled: true, level: 20, sound: .pulse)
        case .full: AlertRule(enabled: false, level: 100, sound: .chime)
        }
    }

    public func matches(_ reading: BatteryReading, threshold: Int) -> Bool {
        switch self {
        case .target, .full: reading.state.isPluggedIn && reading.level >= threshold
        case .low: reading.state == .unplugged && reading.level <= threshold
        }
    }

    fileprivate func hasReset(at level: Int, threshold: Int) -> Bool {
        self == .low ? level >= threshold + 2 : level <= threshold - 2
    }
}

public enum AlertTone: String, Codable, CaseIterable, Identifiable, Sendable {
    case rise, pulse, chime, system, silent

    public var id: Self { self }
    public var title: String {
        switch self {
        case .rise: "Classic Alarm"
        case .pulse: "Beacon Alarm"
        case .chime: "Gentle Alarm"
        case .system: "iPhone Alarm"
        case .silent: "Silent"
        }
    }

    public var filename: String? {
        switch self {
        case .rise: "alarm.wav"
        case .pulse: "beacon.wav"
        case .chime: "gentle.wav"
        case .system, .silent: nil
        }
    }
}

public struct AlertRule: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var level: Int
    public var sound: AlertTone
}

public enum AlertPreset: String, CaseIterable, Identifiable, Sendable {
    case everyday, travel, overnight

    public var id: Self { self }

    public var title: String {
        switch self {
        case .everyday: "Everyday"
        case .travel: "Travel"
        case .overnight: "Overnight"
        }
    }

    public var target: Int {
        switch self {
        case .everyday: 80
        case .travel: 95
        case .overnight: 85
        }
    }

    public var low: Int {
        switch self {
        case .everyday: 20
        case .travel: 25
        case .overnight: 15
        }
    }
}

public struct ChargeRules: Codable, Sendable {
    private struct Delivery: Codable, Sendable {
        let threshold: Int
        let time: Date
    }

    private var rules: [AlertKind: AlertRule] = [:]
    private var deliveries: [AlertKind: Delivery] = [:]

    public init() {}

    public subscript(kind: AlertKind) -> AlertRule {
        get { rules[kind] ?? kind.defaultRule }
        set {
            let previous = self[kind]
            var rule = newValue
            rule.level = min(kind.range.upperBound, max(kind.range.lowerBound, rule.level))
            if kind == .low { rule.level = min(rule.level, self[.target].level - 1) }
            if kind == .target { rule.level = max(rule.level, self[.low].level + 1) }
            if previous.level != rule.level || previous.enabled != rule.enabled {
                deliveries.removeValue(forKey: kind)
            }
            rules[kind] = rule
        }
    }

    public mutating func apply(_ preset: AlertPreset) {
        var target = self[.target]
        target.level = preset.target
        target.enabled = true
        var low = self[.low]
        low.level = preset.low
        low.enabled = true
        if low.level >= self[.target].level {
            self[.target] = target
            self[.low] = low
        } else {
            self[.low] = low
            self[.target] = target
        }
    }

    @discardableResult
    public mutating func rearm(for reading: BatteryReading) -> Bool {
        var changed = false
        for kind in AlertKind.allCases {
            if let delivery = deliveries[kind], kind.hasReset(at: reading.level, threshold: delivery.threshold) {
                deliveries.removeValue(forKey: kind)
                changed = true
            }
        }
        return changed
    }

    public func canDeliver(_ kind: AlertKind, reading: BatteryReading, fromAutomation: Bool = false) -> Bool {
        let rule = self[kind]
        guard rule.enabled, kind.matches(reading, threshold: rule.level) else { return false }
        guard let delivery = deliveries[kind] else { return true }
        // An Equals automation can observe a new crossing after iOS skipped the intervening samples.
        return fromAutomation && reading.level == rule.level &&
            reading.time.timeIntervalSince(delivery.time) >= 10 * 60
    }

    public mutating func markDelivered(_ kind: AlertKind, rule: AlertRule, time: Date = Date()) {
        let current = self[kind]
        if current.enabled && current.level == rule.level {
            deliveries[kind] = Delivery(threshold: rule.level, time: time)
        }
    }
}
