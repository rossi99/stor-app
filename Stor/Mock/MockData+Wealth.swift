#if DEBUG
import Foundation

extension MockData {

    // MARK: - Net worth

    static var netWorth: NetWorth {
        NetWorth(current: 233_940, monthlyChange: 3180, series: [
            NetWorthRange.oneMonth.rawValue: points(days: 30, [232.4, 232.6, 233, 233.2, 233.5, 233.7, 233.94]),
            NetWorthRange.sixMonths.rawValue: points(days: 182, [228.1, 229.4, 230, 231.2, 232.4, 233.94]),
            NetWorthRange.oneYear.rawValue: points(days: 365, [219.4, 221, 222.3, 223.1, 224.8, 226,
                                                               227.2, 228.1, 229.4, 230, 231.2, 233.94]),
            NetWorthRange.all.rawValue: points(days: 2555, [148, 163, 177, 190, 201, 212, 222, 233.94]),
        ])
    }

    /// Spreads values given in thousands evenly across the last `days` days.
    private static func points(days: Int, _ thousands: [Double]) -> [NetWorthPoint] {
        thousands.enumerated().map { index, value in
            let back = days - days * index / max(1, thousands.count - 1)
            return NetWorthPoint(date: daysFromNow(-back), value: value * 1000)
        }
    }

    static let accountGroups: [AccountGroup] = [
        AccountGroup(name: "Ana", ledger: .you, accounts: [
            Account(name: "Monzo Current", kind: "Current account",  value:  2140),
            Account(name: "Vanguard ISA",  kind: "Stocks & shares",  value: 18400),
            Account(name: "Nest Pension",  kind: "Workplace",        value: 41200),
        ]),
        AccountGroup(name: "Joint", ledger: .joint, accounts: [
            Account(name: "Starling Joint",  kind: "The pot",         value:   3410),
            Account(name: "Chase Saver",     kind: "Emergency fund",  value:  11200),
            Account(name: "14 Ashcombe Rd",  kind: "Property, est.",  value: 412000),
        ]),
        AccountGroup(name: "Sam", ledger: .partner, accounts: [
            Account(name: "Lloyds Current",   kind: "Current account", value:  1860),
            Account(name: "Trading 212 ISA",  kind: "Stocks & shares", value:  9750),
            Account(name: "Aviva Pension",    kind: "Workplace",       value: 27800),
        ]),
        AccountGroup(name: "Owed", ledger: nil, accounts: [
            Account(name: "Halifax Mortgage", kind: "2.1% to Mar 2028",  value: -286_400),
            Account(name: "Car loan · Sam",   kind: "4.9% APR",          value:   -6_180),
            Account(name: "Amex",             kind: "Cleared monthly",   value:   -1_240),
        ]),
    ]

    // MARK: - Recaps

    static let recaps: [MonthRecap] = [
        MonthRecap(month: "Jun", year: 2026, total: 3321, budget: 3228, income: 5946, saved: 600,
                   categories: [
                       RecapCategory(name: "Rent & mortgage",  amount: 1420, delta:    0),
                       RecapCategory(name: "Home & repairs",   amount:  210, delta:   96),
                       RecapCategory(name: "Groceries",        amount:  452, delta:  -24),
                       RecapCategory(name: "Eating out",       amount:  168, delta:   12),
                       RecapCategory(name: "Energy & water",   amount:  205, delta:   15),
                       RecapCategory(name: "Transport",        amount:  128, delta:   -6),
                       RecapCategory(name: "Subscriptions",    amount:   42, delta:    0),
                       RecapCategory(name: "Savings transfer", amount:  600, delta:    0),
                       RecapCategory(name: "Other",            amount:   96, delta:   -8),
                   ],
                   takeaway: "Home & repairs ran hot in June — the boiler service and two filter changes landed in the same week."),

        MonthRecap(month: "Jul", year: 2026, total: 3189, budget: 3228, income: 5946, saved: 600,
                   categories: [
                       RecapCategory(name: "Rent & mortgage",  amount: 1420, delta:    0),
                       RecapCategory(name: "Groceries",        amount:  476, delta:   24),
                       RecapCategory(name: "Energy & water",   amount:  190, delta:  -15),
                       RecapCategory(name: "Eating out",       amount:  142, delta:  -26),
                       RecapCategory(name: "Transport",        amount:  140, delta:   12),
                       RecapCategory(name: "Home & repairs",   amount:   55, delta: -155),
                       RecapCategory(name: "Subscriptions",    amount:   47, delta:    5),
                       RecapCategory(name: "Savings transfer", amount:  600, delta:    0),
                       RecapCategory(name: "Other",            amount:  119, delta:   23),
                   ],
                   takeaway: "Your quietest month this year. The £39 under budget rolled into the joint pot rather than being spent."),

        MonthRecap(month: "Aug", year: 2026, total: 3286, budget: 3228, income: 5884, saved: 600,
                   categories: [
                       RecapCategory(name: "Rent & mortgage",  amount: 1420, delta:   0),
                       RecapCategory(name: "Groceries",        amount:  498, delta:  22),
                       RecapCategory(name: "Eating out",       amount:  214, delta:  72),
                       RecapCategory(name: "Energy & water",   amount:  176, delta: -14),
                       RecapCategory(name: "Transport",        amount:  132, delta:  -8),
                       RecapCategory(name: "Home & repairs",   amount:   96, delta:  41),
                       RecapCategory(name: "Subscriptions",    amount:   47, delta:   0),
                       RecapCategory(name: "Savings transfer", amount:  600, delta:   0),
                       RecapCategory(name: "Other",            amount:  103, delta: -16),
                   ],
                   takeaway: "Eating out is the only pot with three consecutive overspends. Raising it to £180 and trimming Transport would balance the month without changing behaviour."),
    ]

    // MARK: - Payslips

    static let payslips: [Payslip] = [
        Payslip(ledger: .you, name: "Ana", gross: 4250, tax: 612.40, nationalInsurance: 284.10,
                received: 3341.28, expected: 3341,
                note: "Expected net £3,341. Landed 28p over — rounding on the pension relief."),
        Payslip(ledger: .partner, name: "Sam", gross: 3180, tax: 389.20, nationalInsurance: 186.40,
                received: 2543.10, expected: 2604.40,
                note: "Expected net £2,604.40. Tax code moved to 1185L mid-month — worth checking with payroll."),
    ]

    // MARK: - Bills

    private static func bill(_ id: String, _ name: String, _ group: String, _ kind: Bill.Kind, _ category: Bill.Category,
                             _ amount: Double, in days: Int? = nil, meta: String = "", estimated: Bool = false,
                             every frequency: Bill.Frequency = .monthly, months: [Int] = [], paidFrom: Ledger = .joint) -> Bill {
        var bill = Bill(id: id, name: name, group: group, kind: kind, category: category, amount: amount, frequency: frequency,
                        months: months, paidFrom: paidFrom, dueDay: days.map { MonthCalendar.day(of: daysFromNow($0)) },
                        meta: meta, isEstimated: estimated, thisMonth: 0)
        bill.thisMonth = landing(bill, in: monthNumber(0))
        return bill
    }

    private static func monthNumber(_ offset: Int) -> Int {
        Int(MonthCalendar.format(MonthCalendar(date: Date()).adding(months: offset), "M"))!
    }

    private static func landing(_ bill: Bill, in month: Int) -> Double {
        bill.months.isEmpty ? bill.monthlyAverage : bill.months.contains(month) ? bill.amount : 0
    }

    static var bills: [Bill] {
        [
            bill("rent", "Rent", "Home", .bill, .essential, 1850, in: 2, meta: "Standing order"),
            bill("council", "Council tax", "Home", .bill, .essential, 212, in: 4, meta: "Direct debit"),
            bill("broadband", "Broadband", "Home", .bill, .essential, 38, in: 8),
            bill("energy", "Energy", "Home", .bill, .essential, 142, in: 11, meta: "Direct debit", estimated: true),
            bill("insurance", "Car insurance", "Car", .bill, .essential, 540, months: [monthNumber(3)]),
            bill("mot", "MOT", "Car", .bill, .essential, 260, months: [monthNumber(3)]),
            bill("groceries", "Groceries", "Groceries", .pot, .essential, 520),
            bill("fuel", "Fuel", "Car", .pot, .essential, 35, every: .weekly),
            bill("eating", "Eating out", "Fun", .pot, .discretionary, 160),
            bill("streaming", "Streaming", "Subscriptions", .bill, .discretionary, 27, in: 6),
            bill("music", "Music", "Subscriptions", .bill, .discretionary, 18, in: 14),
            bill("holiday", "Holiday", "Holiday", .saving, .saving, 250),
            bill("kitchen", "Kitchen", "Kitchen", .saving, .saving, 450),
            bill("isa", "Stocks & shares", "Investing", .investment, .saving, 150),
            bill("gym", "Gym", "", .bill, .discretionary, 38, in: 9, paidFrom: .you),
        ]
    }

    /// Ana and Sam's month, worked out as the server would for these bills.
    static var plan: BudgetPlan {
        let bills = bills, joint = bills.filter { !$0.isPersonal }
        let income = 5945.0, cap = 700.0, fixed = 150.0
        func total(_ month: Int, _ kinds: Set<Bill.Kind>) -> Double {
            joint.filter { kinds.contains($0.kind) }.reduce(0) { $0 + landing($1, in: month) }
        }
        let forecast: [BudgetPlan.ForecastMonth] = (0..<12).map { offset in
            let month = monthNumber(offset)
            let due = total(month, [.bill]), set = total(month, [.pot, .saving])
            let spare = income - due - set - fixed
            let each = min(cap, spare / 2)
            return .init(month: BudgetPlan.key(for: MonthCalendar(date: Date()).adding(months: offset)), bills: due, potsAndSavings: set,
                         addInvesting: spare - each * 2, cashEach: each,
                         extraBills: joint.filter { $0.months.contains(month) }.map(\.name), isShort: spare < 0)
        }
        let now = forecast[0]
        let grouped = Dictionary(grouping: joint.filter { $0.kind != .investment && $0.kind != .saving && $0.thisMonth > 0 }, by: \.group)
            .map { BudgetPlan.Row(name: $0.key, amount: $0.value.reduce(0) { $0 + $1.thisMonth }) }
        let saved = joint.filter { $0.kind == .saving }
        let groups = (grouped + [.init(name: "Savings pots", amount: saved.reduce(0) { $0 + $1.thisMonth }),
                                 .init(name: "Investing", amount: fixed + now.addInvesting),
                                 .init(name: "Cash accounts", amount: now.cashEach * 2)]).sorted { $0.amount > $1.amount }
        let pots = grouped.sorted { $0.amount > $1.amount } + saved.map { .init(name: $0.name, amount: $0.thisMonth) }
        func using(_ category: Bill.Category) -> Double {
            joint.filter { $0.category == category }.reduce(0) { $0 + $1.thisMonth }
        }
        let needs = using(.essential), wants = using(.discretionary), saving = using(.saving)
        return BudgetPlan(
            month: now.month, hub: .you,
            settings: BudgetSettings(essentialPct: 50, discretionaryPct: 30, savingPct: 20, loanAllocation: 0, cashCap: cap),
            income: income, loanRepayments: 0, loanOverpay: 0, fixedInvesting: fixed, addInvesting: now.addInvesting,
            billsAndPots: now.bills + now.potsAndSavings, cashEach: now.cashEach, stays: now.cashEach, bills: bills, groups: groups,
            transfers: [.init(key: "pay:2", kind: .payIn, ledger: .partner, group: nil, amount: 2604, done: true)]
                + pots.enumerated().map { .init(key: "pot:\($1.name)", kind: .pot, ledger: nil, group: $1.name, amount: $1.amount, done: $0 == 0) }
                + [.init(key: "investing:Investing", kind: .investing, ledger: nil, group: "Investing", amount: fixed + now.addInvesting, done: false),
                   .init(key: "cash:2", kind: .cash, ledger: .partner, group: nil, amount: now.cashEach, done: false)],
            split: [.init(category: .essential, allocated: income * 0.5, actual: income * 0.5, using: needs, status: needs > income * 0.5 ? .over : .left),
                    .init(category: .discretionary, allocated: income * 0.3, actual: income * 0.3, using: wants, status: .spare),
                    .init(category: .saving, allocated: income * 0.2, actual: income * 0.5 - wants, using: saving, status: .spare)],
            biggest: joint.filter { $0.kind != .saving && $0.kind != .investment && $0.thisMonth > 0 }
                .sorted { $0.thisMonth > $1.thisMonth }.prefix(8).map { .init(id: $0.id, name: $0.name, group: $0.group, amount: $0.thisMonth) },
            cashAccounts: [.init(ledger: .you, allowance: now.cashEach, personalBills: 38, left: now.cashEach - 38),
                           .init(ledger: .partner, allowance: now.cashEach, personalBills: 45, left: now.cashEach - 45)],
            forecast: forecast)
    }

    // MARK: - Alerts

    static var alerts: [AlertItem] {
        [
            AlertItem(kind: .envelope, date: Date().addingTimeInterval(-7200),
                      title: "Eating out is £23 over",
                      body: "Third month running. Tap to rebalance from Transport, which is 18% under.",
                      tone: .attention),
            AlertItem(kind: .payslip, date: daysFromNow(-1),
                      title: "Sam's net pay was £61.30 short",
                      body: "Expected £2,604.40 after tax and NI. Tax code changed to 1185L.",
                      tone: .attention),
            AlertItem(kind: .jointPot, date: daysFromNow(-3),
                      title: "Both pays landed",
                      body: "£5,945 in. Rent cleared on the 1st.",
                      tone: .positive),
            AlertItem(kind: .goal, date: daysFromNow(-6),
                      title: "Kitchen fund passed 40%",
                      body: "£7,400 of £18,000. On track for May 2028 at the current rate.",
                      tone: .positive, isHighlighted: true),
        ]
    }
}

extension AppState {
    /// A populated household for SwiftUI previews.
    static var preview: AppState { AppState(snapshot: MockData.snapshot, plan: MockData.plan) }
}
#endif
