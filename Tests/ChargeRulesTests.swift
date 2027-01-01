import Foundation
import XCTest
import ChargeCore

final class ChargeRulesTests: XCTestCase {
    private func reading(_ level: Int, _ state: ChargeState) throws -> BatteryReading {
        try XCTUnwrap(BatteryReading(level: level, state: state))
    }

    func testChargeTargetSurvivesRelaunchAndRearmsAfterDrop() throws {
        var rules = ChargeRules()
        let crossing = try reading(83, .charging)
        XCTAssertTrue(rules.canDeliver(.target, reading: crossing))
        rules.markDelivered(.target, rule: rules[.target])
        rules = try JSONDecoder().decode(ChargeRules.self, from: JSONEncoder().encode(rules))
        XCTAssertFalse(rules.canDeliver(.target, reading: crossing))
        XCTAssertFalse(rules.rearm(for: try reading(79, .unplugged)))
        XCTAssertTrue(rules.rearm(for: try reading(78, .unplugged)))
        XCTAssertTrue(rules.canDeliver(.target, reading: crossing))
    }

    func testLowAlertRequiresUnpluggedAndRearmsAfterRecovery() throws {
        var rules = ChargeRules()
        let low = try reading(18, .unplugged)
        XCTAssertFalse(rules.canDeliver(.low, reading: try reading(18, .charging)))
        XCTAssertFalse(rules.canDeliver(.low, reading: try reading(18, .unknown)))
        XCTAssertTrue(rules.canDeliver(.low, reading: low))
        rules.markDelivered(.low, rule: rules[.low])
        XCTAssertFalse(rules.rearm(for: try reading(21, .charging)))
        XCTAssertTrue(rules.rearm(for: try reading(22, .charging)))
        XCTAssertTrue(rules.canDeliver(.low, reading: low))
    }

    func testSoundChangeDoesNotRearmButNewThresholdDoes() throws {
        var rules = ChargeRules()
        let high = try reading(95, .charging)
        rules.markDelivered(.target, rule: rules[.target])
        rules[.target].sound = .silent
        XCTAssertFalse(rules.canDeliver(.target, reading: high))
        rules[.target].level = 90
        XCTAssertTrue(rules.canDeliver(.target, reading: high))
    }

    func testFullRequires100PercentAndRulesKeepTheirOrder() throws {
        var rules = ChargeRules()
        rules[.low].level = 90
        XCTAssertEqual(rules[.low].level, 79)
        rules[.target].level = 3
        XCTAssertEqual(rules[.target].level, 80)
        rules[.full].enabled = true
        XCTAssertFalse(rules.canDeliver(.full, reading: try reading(80, .full)))
        XCTAssertFalse(rules.canDeliver(.full, reading: try reading(100, .unplugged)))
        XCTAssertTrue(rules.canDeliver(.full, reading: try reading(100, .full)))
        XCTAssertNil(BatteryReading(level: -1, state: .unknown))
    }

    func testShortcutsCanAlertOnLaterExactCrossingWithoutAnIntermediateSample() throws {
        let time = Date(timeIntervalSince1970: 1_000)
        var rules = ChargeRules()
        rules.markDelivered(.target, rule: rules[.target], time: time)
        let duplicate = try XCTUnwrap(BatteryReading(level: 80, state: .charging, time: time.addingTimeInterval(1)))
        XCTAssertFalse(rules.canDeliver(.target, reading: duplicate, fromAutomation: true))
        let later = try XCTUnwrap(BatteryReading(level: 80, state: .charging, time: time.addingTimeInterval(601)))
        XCTAssertFalse(rules.canDeliver(.target, reading: later))
        XCTAssertTrue(rules.canDeliver(.target, reading: later, fromAutomation: true))
    }

    func testAppearanceModesRoundTripAndTitlesAreUnique() throws {
        let modes = AppearanceMode.allCases
        XCTAssertEqual(modes.map(\.title), ["Auto", "Light", "Dark"])
        for mode in modes {
            let data = try JSONEncoder().encode(mode)
            XCTAssertEqual(try JSONDecoder().decode(AppearanceMode.self, from: data), mode)
        }
    }

    func testLongAlarmTonesUseBundledFilesAndSystemOptionsStaySilentOrSystem() {
        XCTAssertEqual(AlertTone.rise.filename, "alarm.wav")
        XCTAssertEqual(AlertTone.pulse.filename, "beacon.wav")
        XCTAssertEqual(AlertTone.chime.filename, "gentle.wav")
        XCTAssertNil(AlertTone.system.filename)
        XCTAssertNil(AlertTone.silent.filename)
        XCTAssertEqual(AlertTone.system.title, "iPhone Alarm")
        XCTAssertEqual(AlertTone.silent.title, "Silent")
    }
}
