import ActivityKit
import Foundation

struct ChargeActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let level: Int
        let status: String
        let pluggedIn: Bool
        let updated: Date
        let target: Int?
        let estimateMinutes: ClosedRange<Int>?
    }
}
