import Foundation

public struct ChargeSession: Identifiable, Sendable {
    public enum End: Equatable, Sendable {
        case stillConnected, unplugged, gap
    }

    public var id: Date { first.time }
    public let first: BatteryReading
    public let last: BatteryReading
    public let end: End
    public var duration: TimeInterval { last.time.timeIntervalSince(first.time) }
}

public struct ChargeEstimate: Equatable, Sendable {
    public let minutes: ClosedRange<Int>
    public let target: Int
}

public enum ChargeInsights {
    public static func sessions(in readings: [BatteryReading]) -> [ChargeSession] {
        var sessions: [ChargeSession] = []
        var first: BatteryReading?
        var last: BatteryReading?
        for reading in readings {
            if let start = first, let previous = last {
                let gap = reading.time.timeIntervalSince(previous.time)
                if gap < 0 || gap > 45 * 60 {
                    sessions.append(ChargeSession(first: start, last: previous, end: .gap))
                    first = nil
                    last = nil
                } else if reading.state == .unplugged {
                    sessions.append(ChargeSession(first: start, last: previous, end: .unplugged))
                    first = nil
                    last = nil
                }
            }
            if reading.state.isPluggedIn {
                if first == nil { first = reading }
                last = reading
            }
        }
        if let first, let last {
            sessions.append(ChargeSession(first: first, last: last, end: .stillConnected))
        }
        return Array(sessions.reversed())
    }

    public static func estimate(in readings: [BatteryReading], current: BatteryReading,
                                target: Int) -> ChargeEstimate? {
        let remaining = target - current.level
        guard current.state == .charging, remaining > 0 else { return nil }
        var start = current
        var timeOfProgress: Date?
        for previous in readings.reversed() {
            let age = current.time.timeIntervalSince(previous.time)
            let interval = start.time.timeIntervalSince(previous.time)
            guard age >= 0, age <= 45 * 60, interval >= 0, interval <= 22 * 60,
                  previous.state == .charging, previous.level <= start.level else { break }
            if previous.level < start.level && timeOfProgress == nil {
                timeOfProgress = start.time
            }
            start = previous
        }
        let minutesObserved = current.time.timeIntervalSince(start.time) / 60
        let gained = current.level - start.level
        guard let timeOfProgress, current.time.timeIntervalSince(timeOfProgress) <= 12 * 60,
              minutesObserved >= 4, gained >= 3 else { return nil }
        let projected = minutesObserved * Double(remaining) / Double(gained)
        guard projected <= 180 else { return nil }
        let lower = max(1, Int((projected * 0.8).rounded(.down)))
        let upper = max(lower + 1, Int((projected * 1.35).rounded(.up)))
        return ChargeEstimate(minutes: lower...upper, target: target)
    }
}
