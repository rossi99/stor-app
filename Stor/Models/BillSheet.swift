import Foundation

/// Bills read from a spreadsheet, as CSV or pasted cells, compared with what's already in the plan.
struct BillSheet {
    struct Skipped: Identifiable {
        let id = UUID()
        let name: String
        let reason: String
    }

    private(set) var added: [BillDraft] = []
    /// Already in the plan with a different amount or timing. Everything else about the bill stays as it is.
    private(set) var changed: [(draft: BillDraft, was: Bill)] = []
    private(set) var unchanged = 0
    private(set) var skipped: [Skipped] = []
    private(set) var hasCategories = true

    var drafts: [BillDraft] { added + changed.map(\.draft) }

    private enum Column { case name, amount, group, frequency, category, months, paidFrom }
    private static let columns: [String: Column] = [
        "bill": .name, "name": .name, "expense": .name, "amount": .amount, "cost": .amount, "group": .group,
        "frequency": .frequency, "category": .category, "months": .months, "paid from": .paidFrom,
    ]
    private static let kinds: [String: Bill.Kind] = [
        "loans & debts": .loan, "loans": .loan, "debts": .loan, "investing": .investment, "investments": .investment,
        "savings pots": .saving, "savings": .saving, "fuel": .pot, "groceries": .pot, "eating out": .pot, "dip pot": .pot,
    ]
    private static let frequencies: [String: Bill.Frequency] = [
        "": .monthly, "monthly": .monthly, "weekly": .weekly, "quarterly": .quarterly,
        "yearly": .yearly, "annually": .yearly, "annual": .yearly,
    ]
    private static let categories: [String: Bill.Category] = [
        "essential": .essential, "needs": .essential, "discretionary": .discretionary, "wants": .discretionary,
        "saving": .saving, "savings": .saving,
    ]
    private static let monthNames = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]

    /// Nil when no row names both a bill and an amount column. `yourName` picks out your own cash-account bills.
    init?(text: String, existing: [Bill], yourName: String) {
        var header: [Column: Int]?
        var foundHeader = false
        var unmatched = existing
        for row in Self.rows(in: text) {
            if let next = Self.header(in: row) {
                header = next
                foundHeader = true
                if next[.category] == nil && next[.paidFrom] == nil { hasCategories = false }
                continue
            }
            guard let columns = header else { continue }
            func cell(_ column: Column) -> String {
                guard let i = columns[column], i < row.count else { return "" }
                return row[i]
            }
            let name = cell(.name), amount = cell(.amount), group = cell(.group)
            // What follows is a summary of each person's cash, until the next header.
            if name.lowercased() == "cash accounts" { header = nil; continue }
            let isTotal = ["total", "totals", "subtotal"].contains(name.lowercased().trimmingCharacters(in: [":"]))
            // Headings and notes have neither an amount nor a group.
            if name.isEmpty || isTotal || (amount.isEmpty && group.isEmpty) { continue }

            var draft = BillDraft()
            draft.name = name
            let paidFrom = cell(.paidFrom)
            if !paidFrom.isEmpty && !paidFrom.lowercased().hasPrefix("joint") {
                guard Self.isYours(paidFrom, yourName) else {
                    skipped.append(Skipped(name: name, reason: "Paid from \(paidFrom). Only that person can add it."))
                    continue
                }
                draft.paidFrom = .you
            }
            guard let value = Self.amount(amount) else {
                skipped.append(Skipped(name: name, reason: amount.isEmpty ? "It has no amount." : "“\(amount)” isn’t an amount above zero."))
                continue
            }
            draft.amount = MoneyInput.entry(for: value)
            guard let schedule = Self.schedule(cell(.frequency), months: cell(.months)) else {
                let timing = [cell(.frequency), cell(.months)].filter { !$0.isEmpty }.joined(separator: ", ")
                skipped.append(Skipped(name: name, reason: "Stór can’t plan “\(timing)”."))
                continue
            }
            (draft.schedule, draft.months) = schedule
            draft.kind = Self.kinds[group.lowercased()] ?? Self.kinds[name.lowercased()] ?? .bill
            // Each savings pot is its own transfer.
            draft.group = draft.kind == .saving ? String(name.prefix(60)) : group.isEmpty ? "Household" : group
            let category = cell(.category)
            if category.isEmpty {
                draft.category = draft.kind == .saving || draft.kind == .investment ? .saving : .essential
            } else if let known = Self.categories[category.lowercased()] {
                draft.category = known
            } else {
                skipped.append(Skipped(name: name, reason: "“\(category)” isn’t essential, discretionary or saving."))
                continue
            }
            guard let bill = draft.bill() else {
                skipped.append(Skipped(name: name, reason: "Its name or group is too long."))
                continue
            }

            guard let match = Self.match(bill, in: unmatched) else {
                added.append(draft)
                continue
            }
            let was = unmatched.remove(at: match)
            if was.amount == bill.amount && was.frequency == bill.frequency && was.months == bill.months {
                unchanged += 1
            } else {
                var update = BillDraft(was)
                (update.amount, update.schedule, update.months) = (draft.amount, draft.schedule, draft.months)
                changed.append((update, was))
            }
        }
        guard foundHeader else { return nil }
    }

    /// The closest bill of the same name, since a sheet can list one twice with different months.
    private static func match(_ bill: Bill, in bills: [Bill]) -> Int? {
        let named = bills.indices.filter {
            bills[$0].isPersonal == bill.isPersonal && bills[$0].name.lowercased() == bill.name.lowercased()
        }
        let grouped = named.filter { bills[$0].group.lowercased() == bill.group.lowercased() }
        return grouped.first { bills[$0].months == bill.months } ?? grouped.first ?? named.first
    }

    private static func header(in row: [String]) -> [Column: Int]? {
        var found: [Column: Int] = [:]
        for (i, cell) in row.enumerated() {
            if let column = columns[cell.lowercased()], found[column] == nil { found[column] = i }
        }
        return found[.name] != nil && found[.amount] != nil ? found : nil
    }

    private static func isYours(_ account: String, _ yourName: String) -> Bool {
        func first(_ s: String) -> Substring? { s.lowercased().split { !$0.isLetter }.first }
        return first(yourName) != nil && first(account) == first(yourName)
    }

    /// Reads a sheet's displayed amount, like "£1,225.05".
    private static func amount(_ text: String) -> Double? {
        let digits = text.filter { !"£$€, ".contains($0) && !$0.isWhitespace }
        guard !digits.isEmpty, digits.allSatisfy({ "0123456789.".contains($0) }), let value = Double(digits) else { return nil }
        let pounds = (value * 100).rounded() / 100
        return pounds > 0 && pounds <= MoneyInput.maximum ? pounds : nil
    }

    /// Named months win over the frequency, as long as the two agree on how often it's paid.
    private static func schedule(_ frequency: String, months: String) -> (BillDraft.Schedule, Set<Int>)? {
        guard let frequency = frequencies[frequency.lowercased()] else { return nil }
        let names = months.lowercased().split { !$0.isLetter }
        let numbers = Set(names.compactMap { name in monthNames.firstIndex(of: String(name.prefix(3))).map { $0 + 1 } })
        if months.isEmpty { return (.every(frequency), []) }
        guard !numbers.isEmpty, numbers.count == names.count else { return nil }
        switch frequency {
        case .monthly: break
        case .quarterly where numbers.count == 4: break
        case .yearly where numbers.count == 1: break
        default: return nil
        }
        return (.specificMonths, numbers)
    }

    /// Splits CSV, or the tab-separated text a spreadsheet puts on the clipboard, honouring quoted cells.
    static func rows(in text: String) -> [[String]] {
        let separator: Character = text.contains("\t") ? "\t" : ","
        var rows: [[String]] = [], row: [String] = [], cell = "", quoted = false
        func trimmed() -> String { cell.trimmingCharacters(in: .whitespacesAndNewlines.union(["\u{FEFF}"])) }
        var characters = text.makeIterator()
        var next = characters.next()
        while let c = next {
            next = characters.next()
            if quoted {
                if c != "\"" { cell.append(c) }
                else if next == "\"" { cell.append(c); next = characters.next() }
                else { quoted = false }
            } else if c == "\"" && trimmed().isEmpty {
                quoted = true
                cell = ""
            } else if c == separator || c.isNewline {
                row.append(trimmed())
                cell = ""
                if c.isNewline { rows.append(row); row = [] }
            } else {
                cell.append(c)
            }
        }
        row.append(trimmed())
        return rows + [row]
    }
}
