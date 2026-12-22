import Foundation

/// A spending pot from the payday plan, measured against this month's joint spending in its name.
struct Envelope: Identifiable, Hashable, Sendable {
    let name: String
    let spent: Double
    let budget: Double

    var id: String { name }

    var isOver: Bool { spent > budget }
    var remaining: Double { budget - spent }

    /// Clamped so an overspent envelope shows a full bar rather than overflowing.
    var fraction: Double {
        guard budget > 0 else { return spent > 0 ? 1 : 0 }
        return min(1, spent / budget)
    }

    /// The right-hand figure: what is left, or what it went over by.
    func rightLabel(_ money: MoneyFormatter) -> String {
        isOver ? "\(money(-remaining)) over" : "\(money(remaining)) left"
    }
}
