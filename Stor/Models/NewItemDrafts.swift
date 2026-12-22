import Foundation

/// A shared goal being added or edited. Nothing saved yet counts as £0.
struct GoalDraft: Equatable, Identifiable {
    /// Where its money comes from: a savings pot added with it, one already in the plan, or outside the plan.
    enum Funding: Hashable { case newPot, pot(String), outside }

    var id = UUID().uuidString
    var name = ""
    var target = ""
    var saved = ""
    var monthly = ""
    var funding = Funding.newPot
    private var note = ""
    private var potID = UUID().uuidString

    init(name: String = "", target: String = "", saved: String = "", monthly: String = "", funding: Funding = .newPot) {
        self.name = name
        self.target = target
        self.saved = saved
        self.monthly = monthly
        self.funding = funding
    }

    init(_ goal: Goal) {
        id = goal.id
        name = goal.name
        target = MoneyInput.entry(for: goal.target)
        saved = MoneyInput.entry(for: goal.saved)
        monthly = MoneyInput.entry(for: goal.monthly)
        funding = goal.billId.map(Funding.pot) ?? .outside
        note = goal.note
    }

    func goal() -> Goal? {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, title.count <= 100,
              let target = MoneyInput.amount(from: target), target > 0,
              let saved = saved.isEmpty ? 0 : MoneyInput.amount(from: saved) else { return nil }
        let amount = MoneyInput.amount(from: monthly)
        let billId: String?
        switch funding {
        case .newPot:
            guard let amount, amount > 0 else { return nil }
            billId = potID
        case .pot(let id):
            billId = id
        case .outside:
            guard amount != nil else { return nil }
            billId = nil
        }
        return Goal(id: id, name: title, saved: saved, target: target, monthly: amount ?? 0, note: note, billId: billId)
    }

    /// The savings pot to add to the plan along with the goal.
    func newPot() -> Bill? {
        guard funding == .newPot, let goal = goal() else { return nil }
        return Bill(id: potID, name: goal.name, group: String(goal.name.prefix(60)), kind: .saving, category: .saving,
                    amount: goal.monthly, frequency: .monthly, months: [], paidFrom: .joint, dueDay: nil, meta: "",
                    isEstimated: false, thisMonth: goal.monthly)
    }
}

/// A member's name and take-home pay being edited. Pay left blank counts as nothing yet.
struct MemberDraft: Identifiable, Equatable {
    let ledger: Ledger
    var name: String
    var pay: String

    var id: Ledger { ledger }

    init(_ member: HouseholdMember) {
        ledger = member.ledger
        name = member.name
        pay = member.netPay > 0 ? MoneyInput.entry(for: member.netPay) : ""
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var netPay: Double? { pay.isEmpty ? 0 : MoneyInput.amount(from: pay) }
    var isValid: Bool { netPay != nil && trimmedName.count <= 60 }

    static func drafts(for members: [HouseholdMember]) -> [MemberDraft] { members.map(MemberDraft.init) }
}

/// A recurring bill being added or edited. "Specific months" is a monthly bill landing only in `months`.
struct BillDraft: Equatable, Identifiable {
    enum Schedule: Hashable { case every(Bill.Frequency), specificMonths }

    var id = UUID().uuidString
    var name = ""
    var amount = ""
    var schedule = Schedule.every(.monthly)
    var months: Set<Int> = []
    var paidFrom = Ledger.joint
    var group = ""
    var kind = Bill.Kind.bill
    var category = Bill.Category.essential
    var dueDay: Int?
    var meta = ""
    var isEstimated = false
    /// Kept from the bill being edited, so its row reads right until the plan reloads.
    private var thisMonth: Double?

    init() {}

    /// A common bill offered during setup, waiting for its amount.
    init(starter name: String, group: String, kind: Bill.Kind = .bill, category: Bill.Category = .essential) {
        self.name = name
        self.group = group
        self.kind = kind
        self.category = category
    }

    init(_ bill: Bill) {
        id = bill.id
        name = bill.name
        amount = MoneyInput.entry(for: bill.amount)
        schedule = bill.months.isEmpty ? .every(bill.frequency) : .specificMonths
        months = Set(bill.months)
        paidFrom = bill.paidFrom
        group = bill.group
        kind = bill.kind
        category = bill.category
        dueDay = bill.dueDay
        meta = bill.meta
        isEstimated = bill.isEstimated
        thisMonth = bill.thisMonth
    }

    var hasContent: Bool { !(name + amount + group + meta).trimmingCharacters(in: .whitespaces).isEmpty }

    func bill() -> Bill? {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        // A spending or savings pot with no other home is its own.
        let isPot = kind == .pot || kind == .saving
        let typed = group.trimmingCharacters(in: .whitespacesAndNewlines)
        let pot = typed.isEmpty && isPot ? String(title.prefix(60)) : typed
        guard !title.isEmpty, title.count <= 100, meta.count <= 100,
              let amount = MoneyInput.amount(from: amount), amount > 0,
              paidFrom != .joint || (!pot.isEmpty && pot.count <= 60),
              schedule != .specificMonths || !months.isEmpty,
              dueDay.map({ (1...31).contains($0) }) ?? true else { return nil }
        let frequency: Bill.Frequency = if case .every(let f) = schedule { f } else { .monthly }
        // Cash-account bills sit outside the pots and the 50/30/20 split.
        let personal = paidFrom != .joint
        return Bill(id: id, name: title, group: personal ? "" : pot, kind: personal ? .bill : kind,
                    category: personal ? .discretionary : category, amount: amount, frequency: frequency,
                    months: schedule == .specificMonths ? months.sorted() : [], paidFrom: paidFrom, dueDay: dueDay,
                    meta: meta.trimmingCharacters(in: .whitespacesAndNewlines), isEstimated: isEstimated,
                    thisMonth: thisMonth ?? amount)
    }
}
