#if DEBUG
import Foundation

/// Debug-only fixtures for the Whitfield–Okonkwo household: Ana and Sam, no kids,
/// GBP. Dates are relative to now so populated screens stay coherent.
enum MockData {

    static var snapshot: HouseholdSnapshot {
        HouseholdSnapshot(
            name: "Whitfield–Okonkwo",
            members: members,
            topUpDay: 10,
            ledgers: [LedgerSummary(ledger: .partner, spent: 286)],
            transactions: transactions,
            goals: goals,
            netWorth: netWorth,
            accountGroups: accountGroups,
            recaps: recaps,
            payslips: payslips,
            alerts: alerts
        )
    }

    static func daysFromNow(_ days: Int) -> Date {
        MonthCalendar(date: Date()).adding(days: days)
    }

    // MARK: - People

    static let members: [HouseholdMember] = [
        HouseholdMember(ledger: .you, name: "Ana Whitfield", initials: "AW",
                        role: "owner", netPay: 3341, hasAccount: true),
        HouseholdMember(ledger: .partner, name: "Sam Okonkwo", initials: "SO",
                        role: "member", netPay: 2604, hasAccount: true),
    ]

    // MARK: - Ledger

    static var transactions: [Transaction] {
        [
            Transaction(date: daysFromNow(0), title: "Sainsbury's", category: "Groceries",
                        amount: -46.20, actor: .you, actorName: "Ana", ledger: .joint, tag: "Joint", monogram: "SB"),
            Transaction(date: daysFromNow(0), title: "TfL travel", category: "Transport",
                        amount: -6.80, actor: .partner, actorName: "Sam", ledger: .joint, tag: "Joint", monogram: "TF"),
            Transaction(date: daysFromNow(-1), title: "The Bell", category: "Eating out",
                        amount: -38.50, actor: .partner, actorName: "Sam", ledger: .joint, tag: "50/50", monogram: "BE"),
            Transaction(date: daysFromNow(-1), title: "Boots", category: "Health",
                        amount: -12.40, actor: .you, actorName: "Ana", ledger: .you, tag: "Ana", monogram: "BO"),
            Transaction(date: daysFromNow(-2), title: "Ocado", category: "Groceries",
                        amount: -74.15, actor: .you, actorName: "Ana", ledger: .joint, tag: "Joint", monogram: "OC"),
            Transaction(date: daysFromNow(-2), title: "Screwfix", category: "Home & repairs",
                        amount: -21.90, actor: .partner, actorName: "Sam", ledger: .joint, tag: "60/40", monogram: "SX"),
            Transaction(date: daysFromNow(-2), title: "Ozone Coffee", category: "Coffee & lunch",
                        amount: -3.60, actor: .you, actorName: "Ana", ledger: .you, tag: "Ana", monogram: "OZ"),
            Transaction(date: daysFromNow(-3), title: "Octopus Energy", category: "Energy & water",
                        amount: -142, actor: nil, actorName: nil, ledger: .joint, tag: "DD", monogram: "OE"),
            Transaction(date: daysFromNow(-3), title: "Deliveroo", category: "Eating out",
                        amount: -29.40, actor: .partner, actorName: "Sam", ledger: .joint, tag: "50/50", monogram: "DL"),
            Transaction(date: daysFromNow(-4), title: "Salary · Kite Studio", category: "Income",
                        amount: 3341.28, actor: .you, actorName: "Ana", ledger: .you, tag: "Ana", monogram: "£"),
        ]
    }

    // MARK: - Goals

    static let goals: [Goal] = [
        Goal(id: "kitchen", name: "Kitchen renovation", saved: 7400, target: 18000, monthly: 450, note: "", billId: "kitchen"),
        Goal(id: "japan", name: "Japan, spring", saved: 2340, target: 6000, monthly: 250, note: "", billId: "holiday"),
    ]
}
#endif
