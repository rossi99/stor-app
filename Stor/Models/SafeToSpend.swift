import Foundation

/// What one ledger can still spend this month, worked out from the payday plan.
/// A balance flatters you; this doesn't.
struct SafeToSpend: Equatable {
    /// The cash account's share of payday, or the joint spending pots added up.
    let planned: Double
    /// Bills the cash account pays itself, set aside before any spending.
    let bills: Double
    let spent: Double
    let label: String
    let caption: String

    var remaining: Double { planned - bills - spent }

    /// Nothing planned or spent, so there is no calculation to show.
    var isEmpty: Bool { planned == 0 && bills == 0 && spent == 0 }

    /// An even daily amount for the rest of the month; nil once nothing is left.
    func perDay(daysLeft: Int) -> Double? {
        guard remaining > 0, daysLeft > 0 else { return nil }
        return (remaining / Double(daysLeft)).rounded(.down)
    }
}
