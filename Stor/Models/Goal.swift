import Foundation

/// A shared savings goal, usually filled by one of the plan's savings pots.
struct Goal: Identifiable, Hashable, Codable, Sendable {
    let id: String
    var name: String
    var saved: Double
    var target: Double
    /// Adjusted in £50 steps from the goal card. While a pot funds the goal, that pot's monthly average.
    var monthly: Double
    var note: String
    /// The savings pot that funds it.
    var billId: String?

    static let step: Double = 50
    static let minimumMonthly: Double = 50

    var fraction: Double {
        guard target > 0 else { return 0 }
        return min(1, saved / target)
    }

    var percent: Int { Int((fraction * 100).rounded(.down)) }

    var remaining: Double { max(0, target - saved) }

    /// Months still needed at the current contribution.
    var monthsToGo: Int {
        guard remaining > 0 else { return 0 }
        guard monthly > 0 else { return .max }
        return Int((remaining / monthly).rounded(.up))
    }
}
