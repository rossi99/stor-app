import Foundation

/// One ledger's spending this month. Another member's is only ever this total.
struct LedgerSummary: Codable, Equatable, Sendable {
    let ledger: Ledger
    let spent: Double
}

struct NetWorthPoint: Codable, Equatable, Identifiable, Sendable {
    let date: Date
    let value: Double

    var id: Date { date }
}

struct NetWorth: Codable, Equatable, Sendable {
    let current: Double
    let monthlyChange: Double
    /// Dated points keyed by `NetWorthRange.rawValue`.
    let series: [String: [NetWorthPoint]]
}

/// Everything the household screens render, as returned by the server.
struct HouseholdSnapshot: Codable, Equatable, Sendable {
    var name: String
    var members: [HouseholdMember]
    var topUpDay: Int
    var ledgers: [LedgerSummary]
    var transactions: [Transaction]
    var goals: [Goal]
    var netWorth: NetWorth?
    /// Liabilities are the groups with no ledger.
    var accountGroups: [AccountGroup]
    /// Oldest first.
    var recaps: [MonthRecap]
    var payslips: [Payslip]
    var alerts: [AlertItem]

    /// A brand-new household: two unnamed ledgers either side of an empty pot.
    static let empty = HouseholdSnapshot(
        name: "",
        members: [.placeholder(.you), .placeholder(.partner)],
        topUpDay: 1,
        ledgers: [],
        transactions: [],
        goals: [],
        netWorth: nil,
        accountGroups: [],
        recaps: [],
        payslips: [],
        alerts: []
    )
}
