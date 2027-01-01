import Foundation
import XCTest
import ChargeCore

final class ChargeInsightsTests: XCTestCase {
    private func reading(_ level: Int, _ minute: Int, _ state: ChargeState = .charging) throws -> BatteryReading {
        try XCTUnwrap(BatteryReading(level: level, state: state, time: Date(timeIntervalSince1970: Double(minute * 60))))
    }

    func testForecastRequiresRecentObservedProgress() throws {
        let samples = try [reading(65, 0), reading(67, 4), reading(70, 8)]
        let estimate = ChargeInsights.estimate(in: samples, current: try reading(70, 8), target: 80)
        XCTAssertEqual(estimate?.minutes, 12...21)
        XCTAssertNil(ChargeInsights.estimate(in: samples, current: try reading(70, 21), target: 80))
        XCTAssertNil(ChargeInsights.estimate(in: samples, current: try reading(70, 8, .unplugged), target: 80))
    }

    func testForecastDoesNotJoinSeparateChargingPeriods() throws {
        let samples = try [reading(45, 0), reading(55, 8), reading(55, 9, .unplugged), reading(55, 10)]
        XCTAssertNil(ChargeInsights.estimate(in: samples, current: try reading(56, 11), target: 80))
        XCTAssertNil(ChargeInsights.estimate(in: samples, current: try reading(65, 38), target: 80))
    }

    func testSessionsDistinguishAnUnplugFromAnObservationGap() throws {
        let samples = try [
            reading(30, 0), reading(45, 10), reading(45, 11, .unplugged),
            reading(45, 20), reading(55, 25), reading(62, 80)
        ]
        let sessions = ChargeInsights.sessions(in: samples)
        XCTAssertEqual(sessions.map(\.end), [.stillConnected, .gap, .unplugged])
        XCTAssertEqual(sessions.map(\.duration), [0, 300, 600])
        XCTAssertEqual(sessions.map(\.last.level), [62, 55, 45])
    }

    func testPresetsReplaceExtremesAndDoNotChangeTonesOrFullAlert() {
        var rules = ChargeRules()
        rules[.low].level = 1
        rules[.target].level = 2
        rules[.target].sound = .silent
        rules[.low].enabled = false
        rules[.full].enabled = true
        rules.apply(.travel)
        XCTAssertEqual(rules[.target].level, 95)
        XCTAssertEqual(rules[.low].level, 25)
        XCTAssertTrue(rules[.low].enabled)
        XCTAssertEqual(rules[.target].sound, .silent)
        XCTAssertTrue(rules[.full].enabled)

        rules[.low].level = 90
        rules.apply(.everyday)
        XCTAssertEqual(rules[.target].level, 80)
        XCTAssertEqual(rules[.low].level, 20)
    }
}
