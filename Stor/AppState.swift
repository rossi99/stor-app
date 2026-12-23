import SwiftUI

@MainActor
@Observable
final class AppState {

    enum LoadState { case loading, loaded, failed }

    private let backend: any StorBackend
    private let clock: () -> Date

    init(backend: any StorBackend, snapshot: HouseholdSnapshot = .empty, plan: BudgetPlan? = nil,
         clock: @escaping () -> Date = Date.init) {
        self.backend = backend
        self.snapshot = snapshot
        self.clock = clock
        self.plan = plan ?? .empty(month: BudgetPlan.key(for: clock()))
    }

    #if DEBUG
    convenience init(snapshot: HouseholdSnapshot = .empty, plan: BudgetPlan? = nil, clock: @escaping () -> Date = Date.init) {
        self.init(backend: LocalBackend(), snapshot: snapshot, plan: plan, clock: clock)
    }
    #endif

    // MARK: - Data

    var snapshot: HouseholdSnapshot
    /// This month's budget plan, bills included.
    var plan: BudgetPlan
    var loadState: LoadState = .loaded
    /// A write the server refused, already rolled back, waiting to be shown.
    var syncError: String?

    var month: MonthCalendar { MonthCalendar(date: clock()) }

    /// Goes up at sign-out, so nothing still loading or queued reaches the next account.
    private var session = 0
    private var pendingWrites = 0
    /// Goes up with every write; a load that overlapped one may be missing it.
    private var writeCount = 0
    private var lastWrite: Task<Void, Never>?
    private var needsRefresh = false
    private var needsPlan = false

    func loadHousehold() async {
        loadState = .loading
        let month = planMonth, session = session
        async let household = backend.loadHousehold()
        async let currentPlan = backend.loadPlan(month: month)
        do {
            let fresh = try await household
            // A plan that fails to load reads as an empty month rather than failing the household.
            let freshPlan = (try? await currentPlan) ?? .empty(month: month)
            guard session == self.session else { return }
            snapshot = fresh
            plan = freshPlan
            addedTransactions = []
            loadState = .loaded
        } catch {
            _ = try? await currentPlan
            guard session == self.session else { return }
            loadState = .failed
            if error as? BackendError == .invalidCredentials { expireSession() }
        }
    }

    /// Picks up the rest of the household's changes, and a new month, without leaving the screen.
    func refresh() async {
        guard isAuthenticated, loadState == .loaded else { return }
        #if DEBUG
        // The offline backend keeps nothing, so reloading it would undo what was just added.
        if backend is LocalBackend { return }
        #endif
        let month = planMonth, session = session, writes = writeCount
        async let household = backend.loadHousehold()
        async let currentPlan = backend.loadPlan(month: month)
        do {
            let fresh = try await household
            let freshPlan = try? await currentPlan
            guard session == self.session else { return }
            guard pendingWrites == 0, writes == writeCount else {
                needsRefresh = true
                if pendingWrites == 0 { await refresh() }
                return
            }
            needsRefresh = false
            snapshot = fresh
            // Every write has landed, so the server's list and totals already count these.
            addedTransactions = []
            apply(freshPlan, month: month)
        } catch {
            _ = try? await currentPlan
            guard session == self.session else { return }
            if error as? BackendError == .invalidCredentials { expireSession() }
        }
    }

    var planMonth: String { BudgetPlan.key(for: clock()) }

    /// Picks up the server's recalculation after a write that changes the plan.
    func refreshPlan() async {
        let month = planMonth, session = session, writes = writeCount
        let fresh = try? await backend.loadPlan(month: month)
        guard session == self.session else { return }
        guard pendingWrites == 0, writes == writeCount else {
            needsPlan = true
            if pendingWrites == 0 { await refreshPlan() }
            return
        }
        apply(fresh, month: month)
    }

    private func apply(_ fresh: BudgetPlan?, month: String) {
        needsPlan = false
        if let fresh {
            plan = fresh
        } else if plan.month != month {
            plan = .empty(month: month)
        }
    }

    /// Any month's plan, for browsing without replacing this month's.
    func loadPlan(month: String) async -> BudgetPlan? {
        try? await backend.loadPlan(month: month)
    }

    /// Sends a write after the local change, in the order they were made. A failure undoes it, tells the
    /// user and reloads, since the undo can't tell what else changed or how much the server kept.
    private func sync(failure: String, refreshesPlan: Bool = false, undo: @escaping () -> Void,
                      _ call: @escaping (any StorBackend) async throws -> Void) {
        let backend = backend, session = session, earlier = lastWrite
        pendingWrites += 1
        writeCount += 1
        lastWrite = Task {
            await earlier?.value
            guard session == self.session else { return }
            do {
                try await call(backend)
                guard session == self.session else { return }
                if refreshesPlan { needsPlan = true }
            } catch {
                guard session == self.session else { return }
                undo()
                if error as? BackendError == .invalidCredentials { return expireSession() }
                syncError = failure
                needsRefresh = true
            }
            pendingWrites -= 1
            guard pendingWrites == 0, needsRefresh || needsPlan else { return }
            Task { needsRefresh ? await refresh() : await refreshPlan() }
        }
    }

    /// The server stopped accepting the session, so go back to the gate rather than failing every save.
    private func expireSession() {
        guard isAuthenticated else { return }
        signOut()
        authError = "Your session has ended. Sign in again."
    }

    // MARK: - Session

    var isAuthenticated = false
    var isAuthenticating = false
    /// Checking a stored session at launch, before showing the sign-in gate.
    var isRestoring = false
    /// The stored session couldn't be checked, so it may still be good.
    var restoreFailed = false
    var authError: String?
    var userEmail = ""
    var signInMethod: SignInMethod = .password
    var hasCompletedSetup = false
    var onboardingStep = 0

    // MARK: - Preferences

    var currency: Currency = .gbp
    var privacyMode = false
    var showPayslipCheck = true

    var topUpDay: Int {
        get { snapshot.topUpDay }
        set {
            let previous = snapshot.topUpDay
            snapshot.topUpDay = newValue
            sync(failure: "Your payday couldn’t be saved.", undo: { [weak self] in
                self?.snapshot.topUpDay = previous
            }) { try await $0.setTopUpDay(newValue) }
        }
    }

    var money: MoneyFormatter {
        MoneyFormatter(currency: currency, privacyMode: privacyMode)
    }

    // MARK: - Navigation

    var selectedTab: AppTab = .home
    var homePath: [Route] = []

    // MARK: - Household

    var members: [HouseholdMember] {
        get { snapshot.members }
        set { snapshot.members = newValue }
    }

    /// Ledgers in display order: you, the joint pot, then everyone else.
    var ledgers: [Ledger] {
        [.you, .joint] + members.map(\.ledger).filter { $0 != .you }
    }

    /// Where a spend can be paid from. Someone with their own account records theirs themselves, as only they can see it.
    var spendableLedgers: [Ledger] {
        ledgers.filter { $0 == .you || $0 == .joint || !member($0).hasAccount }
    }

    /// People in the household, 1 to 4. The server refuses to remove anyone with spending recorded.
    var householdSize: Int {
        get { members.count }
        set {
            guard Ledger.people.indices.contains(newValue - 1), newValue != members.count else { return }
            let previous = members
            members = Ledger.people.prefix(newValue).map { ledger in
                previous.first { $0.ledger == ledger } ?? .placeholder(ledger)
            }
            if !ledgers.contains(ledger) { ledger = .joint }
            if let feedFilter, !ledgers.contains(feedFilter) { self.feedFilter = nil }
            sync(failure: "Your household size couldn’t be changed. Anyone with spending recorded can’t be removed.", refreshesPlan: true, undo: { [weak self] in
                self?.members = previous
            }) { try await $0.setHouseholdSize(newValue) }
        }
    }

    /// Only the household's owner can invite people or change its size.
    var isOwner: Bool { you.role != "member" }

    /// A seat nobody has claimed, so an invite is worth offering.
    var canInvite: Bool { isOwner && members.contains { !$0.hasAccount } }

    @discardableResult
    func saveMembers(_ drafts: [MemberDraft]) -> Bool {
        guard !drafts.isEmpty, drafts.allSatisfy(\.isValid) else { return false }
        let previous = members
        let profiles = drafts.map { MemberProfile(ledger: $0.ledger, name: $0.trimmedName, netPay: $0.netPay ?? 0) }
        for profile in profiles {
            guard let i = members.firstIndex(where: { $0.ledger == profile.ledger }) else { continue }
            members[i].name = profile.name
            members[i].initials = HouseholdMember.initials(of: profile.name)
            members[i].netPay = profile.netPay
        }
        sync(failure: "Those names and pay couldn’t be saved.", refreshesPlan: true, undo: { [weak self] in
            self?.members = previous
        }) { try await $0.saveMembers(profiles) }
        return true
    }

    func createInvite() async -> Result<Invite, BackendError> {
        do {
            return .success(try await backend.createInvite())
        } catch {
            return .failure(error as? BackendError ?? .server(0))
        }
    }

    /// Moves this account into the household behind the code. Returns why it couldn't, or nil once joined.
    func joinHousehold(code: String) async -> String? {
        do {
            let session = try await backend.joinHousehold(code: code)
            hasCompletedSetup = session.hasCompletedSetup
            await loadHousehold()
            resumeOnboarding()
            return nil
        } catch {
            return (error as? BackendError)?.message ?? "Couldn’t reach Stór. Check your connection and try again."
        }
    }

    var you: HouseholdMember { member(.you) }
    var partner: HouseholdMember { member(.partner) }

    func member(_ ledger: Ledger) -> HouseholdMember {
        members.first { $0.ledger == ledger } ?? .placeholder(ledger)
    }

    func name(for ledger: Ledger) -> String {
        ledger == .joint ? "Joint" : member(ledger).firstName
    }

    // MARK: - Ledger selection

    var ledger: Ledger = .joint {
        didSet { expandedCategory = nil }
    }

    /// The recap row currently expanded, if any.
    var expandedCategory: String?

    func toggleExpanded(_ name: String) {
        expandedCategory = expandedCategory == name ? nil : name
    }

    // MARK: - Spending

    /// This month's money out of a ledger. Other people's personal spending arrives only as a total.
    func spent(from ledger: Ledger) -> Double {
        let isVisible = ledger == .joint || ledger == .you
        let visible = isVisible ? allTransactions : addedTransactions
        let total = visible.filter { $0.ledger == ledger && $0.amount < 0 && month.isSameMonth($0.date) }
            .reduce(0) { $0 - $1.amount }
        return isVisible ? total : total + (snapshot.ledgers.first { $0.ledger == ledger }?.spent ?? 0)
    }

    /// The plan's spending pots against joint spending in their name, most used first.
    var pots: [Envelope] {
        let spending = Dictionary(grouping: allTransactions.filter { $0.ledger == .joint && $0.amount < 0 && month.isSameMonth($0.date) },
                                  by: { $0.category.lowercased() })
        return Dictionary(grouping: plan.bills.filter { $0.kind == .pot && !$0.isPersonal && $0.thisMonth > 0 },
                          by: { $0.name.lowercased() })
            .map { key, bills in
                Envelope(name: bills[0].name, spent: (spending[key] ?? []).reduce(0) { $0 - $1.amount },
                         budget: bills.reduce(0) { $0 + $1.thisMonth })
            }
            .sorted {
                if $0.isOver != $1.isOver { return $0.isOver }
                return ($0.fraction, $1.name) > ($1.fraction, $0.name)
            }
    }

    /// Joint spending this month that no pot was planned for.
    var unplannedSpending: Double {
        max(0, spent(from: .joint) - pots.reduce(0) { $0 + $1.spent })
    }

    /// Joint spending is filed under the plan's pots first, so it counts against them.
    func categories(for ledger: Ledger) -> [String] {
        guard ledger == .joint else { return SpendDraft.categories }
        let names = pots.map(\.name).sorted()
        let taken = Set(names.map { $0.lowercased() })
        return names + SpendDraft.categories.filter { !taken.contains($0.lowercased()) }
    }

    // MARK: - Safe to spend

    var safeToSpend: SafeToSpend { safeToSpend(for: ledger) }

    func safeToSpend(for ledger: Ledger) -> SafeToSpend {
        let spent = spent(from: ledger)
        if ledger == .joint {
            let planned = pots.reduce(0) { $0 + $1.budget }
            return SafeToSpend(planned: planned, bills: 0, spent: spent, label: "Left in your pots",
                               caption: planned == 0 && spent == 0
                                   ? "Add a spending pot, like groceries, to see what’s left of it as you spend."
                                   : "across the joint spending pots this month")
        }
        // Without pay the plan's cash is only the bills shared out as a debt, so there is nothing to spend yet.
        let account = plan.income > 0 ? plan.cashAccounts.first { $0.ledger == ledger } : nil
        let bills = account?.personalBills ?? 0
        let caption = account == nil && spent == 0
            ? "Add take-home pay and bills, and this shows the cash left after them."
            : bills > 0 ? "after \(money(bills)) of personal bills" : "from this month’s cash account"
        return SafeToSpend(planned: account?.allowance ?? 0, bills: bills, spent: spent,
                           label: "Safe to spend · \(name(for: ledger))", caption: caption)
    }

    // MARK: - Transactions

    /// Spends added since the last load sit in front of the server's list.
    var addedTransactions: [Transaction] = []
    var feedFilter: Ledger?

    var allTransactions: [Transaction] {
        addedTransactions + snapshot.transactions
    }

    var filteredTransactions: [Transaction] {
        guard let feedFilter else { return allTransactions }
        return allTransactions.filter { $0.ledger == feedFilter }
    }

    /// Day headings in encounter order, each with its rows.
    var transactionGroups: [(label: String, rows: [Transaction])] {
        var order: [String] = []
        var rows: [String: [Transaction]] = [:]
        for tx in filteredTransactions {
            let label = dayLabel(tx.date)
            if rows[label] == nil { order.append(label) }
            rows[label, default: []].append(tx)
        }
        return order.map { ($0, rows[$0] ?? []) }
    }

    private func dayLabel(_ date: Date) -> String {
        let label = MonthCalendar.format(date, "EEE d MMM")
        return month.isToday(date) ? "Today · \(label)" : label
    }

    /// Yours to remove: joint spending, or your own.
    func canDelete(_ spend: Transaction) -> Bool { spend.ledger == .joint || spend.ledger == .you }

    func deleteSpend(_ spend: Transaction) {
        guard canDelete(spend) else { return }
        let added = addedTransactions, saved = snapshot.transactions
        addedTransactions.removeAll { $0.id == spend.id }
        snapshot.transactions.removeAll { $0.id == spend.id }
        sync(failure: "That spend couldn’t be deleted.", undo: { [weak self] in
            self?.addedTransactions = added
            self?.snapshot.transactions = saved
        }) { try await $0.deleteSpend(id: spend.id) }
    }

    // MARK: - Goals

    /// A goal's monthly amount follows the pot that funds it.
    var goals: [Goal] {
        snapshot.goals.map { goal in
            guard let pot = pot(funding: goal) else { return goal }
            var goal = goal
            goal.monthly = pot.monthlyAverage
            return goal
        }
    }

    func pot(funding goal: Goal) -> Bill? {
        goal.billId.flatMap { id in plan.bills.first { $0.id == id } }
    }

    /// Savings pots `goalID` could use; one pot funds one goal, or the money would count twice.
    func fundingPots(for goalID: String) -> [Bill] {
        let taken = Set(snapshot.goals.filter { $0.id != goalID }.compactMap(\.billId))
        return plan.bills.filter { $0.kind == .saving && !$0.isPersonal && !taken.contains($0.id) }
    }

    /// A pot paid weekly or in certain months is changed from the bill itself.
    func canAdjust(_ goal: Goal) -> Bool {
        goal.billId == nil || pot(funding: goal)?.isPlainMonthly == true
    }

    func adjustGoal(_ id: String, by delta: Double) {
        guard let goal = goals.first(where: { $0.id == id }), canAdjust(goal) else { return }
        let monthly = max(Goal.minimumMonthly, goal.monthly + delta)
        if let pot = pot(funding: goal) {
            var draft = BillDraft(pot)
            draft.amount = MoneyInput.entry(for: monthly)
            saveBill(draft)
        } else {
            guard let i = snapshot.goals.firstIndex(where: { $0.id == id }) else { return }
            snapshot.goals[i].monthly = monthly
            // Only the amount, so what someone else just saved towards it isn't overwritten.
            sync(failure: "Your \(goal.name) goal couldn’t be changed.", undo: { [weak self] in
                guard let self, let i = snapshot.goals.firstIndex(where: { $0.id == id }) else { return }
                snapshot.goals[i].monthly = goal.monthly
            }) { try await $0.setGoalMonthly(id: id, monthly: monthly) }
        }
    }

    /// Adds the goal, or replaces the one with the same id, along with any savings pot it needs.
    @discardableResult
    func saveGoal(_ draft: GoalDraft) -> Bool {
        guard let goal = draft.goal() else { return false }
        let pot = draft.newPot()
        if pot == nil, let billId = goal.billId, !fundingPots(for: goal.id).contains(where: { $0.id == billId }) { return false }
        let goals = snapshot.goals, bills = plan.bills
        let index = goals.firstIndex { $0.id == goal.id }
        if let index { snapshot.goals[index] = goal } else { snapshot.goals.append(goal) }
        if let pot { plan.bills.append(pot) }
        sync(failure: "Your \(goal.name) goal couldn’t be saved.", refreshesPlan: pot != nil, undo: { [weak self] in
            self?.snapshot.goals = goals
            self?.plan.bills = bills
        }) { backend in
            if let pot { try await backend.saveBill(pot) }
            do {
                if index == nil { try await backend.createGoal(goal) } else { try await backend.updateGoal(goal) }
            } catch {
                // Only a refusal: after a lost reply the goal may exist, and deleting its pot would unlink it.
                let isRefusal = switch error as? BackendError {
                case .server(let status): (400..<500).contains(status)
                case .emailTaken, .notFound: true
                default: false
                }
                if let pot, isRefusal { try? await backend.deleteBill(id: pot.id) }
                throw error
            }
        }
        return true
    }

    /// `withPot` also takes its savings pot out of the plan.
    func deleteGoal(_ goal: Goal, withPot: Bool = false) {
        let goals = snapshot.goals, bills = plan.bills
        let potID = withPot ? goal.billId : nil
        snapshot.goals.removeAll { $0.id == goal.id }
        if let potID { plan.bills.removeAll { $0.id == potID } }
        sync(failure: "Your \(goal.name) goal couldn’t be deleted.", refreshesPlan: potID != nil, undo: { [weak self] in
            self?.snapshot.goals = goals
            self?.plan.bills = bills
        }) { backend in
            try await backend.deleteGoal(id: goal.id)
            if let potID { try await backend.deleteBill(id: potID) }
        }
    }

    // MARK: - Learn

    var lessons: [Lesson] { Lesson.all(plan: plan, goals: goals, money: money) }

    /// Opened from Home, for Learn to scroll to.
    var focusedLesson: Lesson.Topic?

    func openLesson(_ topic: Lesson.Topic) {
        focusedLesson = topic
        selectedTab = .learn
    }

    var featuredLesson: Lesson? { Lesson.featured(lessons, on: clock()) }

    // MARK: - Bills

    /// Joint bills with a due day still to come this month, soonest first. Nothing lands this month means not upcoming.
    var upcomingBills: [Bill] {
        let today = month.startOfToday()
        return plan.bills
            .filter { !$0.isPersonal && $0.thisMonth > 0 && ($0.dueDate(in: month) ?? .distantPast) >= today }
            .sorted { $0.dueDate(in: month)! < $1.dueDate(in: month)! }
    }

    /// Joint bills by group, largest group first, then your cash-account bills under "Your cash account".
    var billGroups: [(name: String, total: Double, bills: [Bill])] {
        let joint = Dictionary(grouping: plan.bills.filter { !$0.isPersonal }, by: \.group)
            .map { (name: $0.key, total: $0.value.reduce(0) { $0 + $1.thisMonth },
                    bills: $0.value.sorted { ($0.thisMonth, $1.name) > ($1.thisMonth, $0.name) }) }
            .sorted { ($0.total, $1.name) > ($1.total, $0.name) }
        let own = plan.bills.filter(\.isPersonal)
        return own.isEmpty ? joint : joint + [(name: "Your cash account", total: own.reduce(0) { $0 + $1.thisMonth }, bills: own)]
    }

    /// Groups already in use, for picking a pot.
    var billGroupNames: [String] {
        Array(Set(plan.bills.filter { !$0.isPersonal }.map(\.group))).sorted()
    }

    @discardableResult
    func saveBill(_ draft: BillDraft) -> Bool { saveBills([draft]) }

    /// Adds each bill, or replaces the one with the same id, then reloads the plan once.
    @discardableResult
    func saveBills(_ drafts: [BillDraft]) -> Bool {
        let bills = drafts.compactMap { $0.bill() }
        guard !bills.isEmpty, bills.count == drafts.count else { return false }
        let previous = plan.bills, goals = snapshot.goals
        for bill in bills {
            if let i = plan.bills.firstIndex(where: { $0.id == bill.id }) {
                plan.bills[i] = bill
            } else {
                plan.bills.append(bill)
            }
            if bill.kind != .saving { unlinkGoal(from: bill.id) }
        }
        sync(failure: bills.count == 1 ? "\(bills[0].name) couldn’t be saved." : "Some of your bills couldn’t be saved.",
             refreshesPlan: true, undo: { [weak self] in
            self?.plan.bills = previous
            self?.snapshot.goals = goals
        }) { backend in
            for bill in bills { try await backend.saveBill(bill) }
        }
        return true
    }

    func deleteBill(_ bill: Bill) {
        let previous = plan.bills, goals = snapshot.goals
        plan.bills.removeAll { $0.id == bill.id }
        unlinkGoal(from: bill.id)
        sync(failure: "\(bill.name) couldn’t be deleted.", refreshesPlan: true, undo: { [weak self] in
            self?.plan.bills = previous
            self?.snapshot.goals = goals
        }) { try await $0.deleteBill(id: bill.id) }
    }

    /// The server keeps a goal whose savings pot has gone, no longer funded by the plan.
    private func unlinkGoal(from billID: String) {
        for i in snapshot.goals.indices where snapshot.goals[i].billId == billID { snapshot.goals[i].billId = nil }
    }

    // MARK: - Plan

    @discardableResult
    func saveBudget(_ settings: BudgetSettings) -> Bool {
        guard min(settings.essentialPct, settings.discretionaryPct, settings.savingPct) >= 0,
              settings.essentialPct + settings.discretionaryPct + settings.savingPct == 100,
              settings.loanAllocation >= 0, (settings.cashCap ?? 0) >= 0 else { return false }
        let previous = plan.settings
        plan.settings = settings
        sync(failure: "Your budget settings couldn’t be saved.", refreshesPlan: true, undo: { [weak self] in
            self?.plan.settings = previous
        }) { try await $0.saveBudget(settings) }
        return true
    }

    var nextTransfer: BudgetPlan.Transfer? { plan.transfers.first { !$0.done } }

    /// Pay and at least one bill, which is all the plan needs to say something useful.
    var hasPlan: Bool { plan.income > 0 && !plan.bills.isEmpty }

    /// "Sam’s pay into Ana’s account", naming the hub from its own plan.
    func title(of transfer: BudgetPlan.Transfer, hub: Ledger) -> String {
        switch transfer.kind {
        case .payIn: "\(member(transfer.ledger ?? .partner).possessive) pay into \(member(hub).possessive) account"
        case .pot: "\(transfer.group ?? "Pot") pot"
        case .investing: "\(transfer.group ?? "Investing")"
        case .cash: "\(member(transfer.ledger ?? .partner).possessive) cash account"
        }
    }

    /// Ticks or unticks a payday transfer. Another month's plan, being browsed, updates its own copy.
    func setTransfer(_ key: String, done: Bool, month: String) {
        func mark(_ value: Bool) {
            guard plan.month == month, let i = plan.transfers.firstIndex(where: { $0.key == key }) else { return }
            plan.transfers[i].done = value
        }
        mark(done)
        sync(failure: "That transfer couldn’t be ticked off.", undo: { mark(!done) }) {
            try await $0.setTransfer(month: month, key: key, done: done)
        }
    }

    // MARK: - Wealth

    var netWorthRange: NetWorthRange = .oneYear
    var showLiabilities = true

    var accountGroups: [AccountGroup] {
        snapshot.accountGroups.filter { showLiabilities || $0.ledger != nil }
    }

    var hasLiabilities: Bool { snapshot.accountGroups.contains { $0.ledger == nil } }

    var netWorthPoints: [NetWorthPoint] {
        snapshot.netWorth?.series[netWorthRange.rawValue] ?? []
    }

    /// Change across the selected window, in pounds.
    var netWorthRangeGain: Double {
        guard let first = netWorthPoints.first, let last = netWorthPoints.last else { return 0 }
        return (last.value - first.value).rounded()
    }

    // MARK: - Recap

    var selectedRecapID: String?

    /// The chosen month, falling back to the latest finished one.
    var recap: MonthRecap? {
        snapshot.recaps.first { $0.id == selectedRecapID } ?? snapshot.recaps.last
    }

    // MARK: - Add spend

    var isAddingSpend = false
    var draft = SpendDraft()

    func openAddSpend(for source: Ledger? = nil) {
        draft = SpendDraft()
        let source = source ?? ledger
        draft.ledger = spendableLedgers.contains(source) ? source : .you
        draft.splitsWithPartner = members.count == 2
        draft.category = categories(for: draft.ledger)[0]
        isAddingSpend = true
    }

    func cancelAddSpend() {
        isAddingSpend = false
        draft = SpendDraft()
    }

    /// A bill the plan already sets money aside for that this spend looks like: the same words, or the same amount.
    func plannedBill(matching draft: SpendDraft) -> Bill? {
        func words(_ text: String) -> Set<Substring> { Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }) }
        let bills = plan.bills.filter {
            $0.kind != .pot && $0.thisMonth > 0 && (draft.ledger == .joint ? !$0.isPersonal : $0.paidFrom == draft.ledger)
        }
        let merchant = words(draft.merchant)
        return bills.first { bill in
            let name = words(bill.name)
            return !merchant.isEmpty && !name.isEmpty && (name.isSubset(of: merchant) || merchant.isSubset(of: name))
        } ?? bills.first { abs($0.amount - draft.amount) < 0.005 || abs($0.thisMonth - draft.amount) < 0.005 }
    }

    /// Commits the draft and drops the user into the ledger to see it land.
    func commitSpend() {
        guard draft.isValid else { return }
        let spend = draft.asTransaction(date: clock()) { self.name(for: $0) }
        let amount = money(draft.amount, decimals: 2)
        addedTransactions.insert(spend, at: 0)
        isAddingSpend = false
        draft = SpendDraft()
        feedFilter = nil
        selectedTab = .spending
        sync(failure: "Your \(amount) spend couldn’t be saved, so it was removed. Please add it again.", undo: { [weak self] in
            self?.addedTransactions.removeAll { $0.id == spend.id }
        }) { try await $0.addSpend(spend) }
    }

    // MARK: - Auth

    /// An existing account has already been through setup, so signing in lands
    /// straight in the app rather than replaying the steps.
    func signIn(email: String, password: String) async {
        await authenticate { try await $0.signIn(email: email, password: password) }
    }

    func signUp(email: String, code: String, password: String) async {
        await authenticate(rejected: Self.codeRejected) { try await $0.signUp(email: email, code: code, password: password) }
    }

    /// Sets a new password with the emailed code and signs in; every other device is signed out.
    func resetPassword(email: String, code: String, password: String) async {
        await authenticate(rejected: Self.codeRejected) { try await $0.resetPassword(email: email, code: code, password: password) }
    }

    private static let codeRejected = "That code isn’t right or has expired. Check it, or send a new one."

    /// Emails the code a new account or a password reset needs. False, with `authError` set, when it couldn't.
    /// Asking again too soon is true with a message, because the last code still works.
    func requestCode(for email: String, isNew: Bool) async -> Bool {
        guard !isAuthenticating else { return false }
        isAuthenticating = true
        authError = nil
        defer { isAuthenticating = false }
        do {
            if isNew { try await backend.requestSignUpCode(email: email) } else { try await backend.requestPasswordReset(email: email) }
            return true
        } catch BackendError.tooManyAttempts {
            authError = "A code was sent recently. Check your inbox and junk folder, or try again later."
            return true
        } catch BackendError.server(503) {
            authError = isNew ? "We can’t send emails at the moment. Continue with Google instead, or try again later."
                : "We can’t send emails at the moment, so your password can’t be reset yet. Try again later."
        } catch {
            authError = (error as? BackendError)?.message ?? "Couldn’t reach Stór. Check your connection and try again."
        }
        return false
    }

    /// Creates the account and its household on first use, like sign-up.
    func signIn(provider: SignInMethod, idToken: String) async {
        await authenticate { try await $0.signIn(provider: provider, idToken: idToken) }
    }

    /// Whether the email is new or how its account signs in; nil, with `authError` set, when the check fails.
    func lookUpEmail(_ email: String) async -> EmailAccount? {
        guard !isAuthenticating else { return nil }
        isAuthenticating = true
        authError = nil
        defer { isAuthenticating = false }
        do {
            return try await backend.lookUpEmail(email)
        } catch {
            authError = (error as? BackendError)?.message
                ?? "Couldn’t reach Stór. Check your connection and try again."
            return nil
        }
    }

    private func authenticate(rejected: String? = nil, _ call: (any StorBackend) async throws -> AuthSession) async {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        authError = nil
        defer { isAuthenticating = false }
        do {
            await begin(try await call(backend))
        } catch {
            authError = error as? BackendError == .invalidCredentials ? rejected ?? BackendError.invalidCredentials.message : (error as? BackendError)?.message
                ?? "Couldn’t reach Stór. Check your connection and try again."
        }
    }

    /// Picks up a session saved on an earlier launch. Only a session the server refuses leads back to the
    /// sign-in gate; being offline doesn't mean being signed out.
    func restoreSession() async {
        isRestoring = true
        restoreFailed = false
        defer { isRestoring = false }
        do {
            if let session = try await backend.restoreSession() { await begin(session) }
        } catch {
            restoreFailed = error as? BackendError != .invalidCredentials
        }
    }

    /// Asks for the emailed deletion code; returns why it couldn't, or nil once it is on its way.
    func requestDeletionCode() async -> String? {
        do {
            try await backend.requestDeletionCode()
            return nil
        } catch BackendError.server(503) {
            return "We can’t send emails at the moment, so your account can’t be deleted yet. Try again later."
        } catch {
            return (error as? BackendError)?.message ?? "Couldn’t reach Stór. Check your connection and try again."
        }
    }

    /// Deletes the account; returns why it couldn't, or nil once it is gone and the app is back at the gate.
    func deleteAccount(_ proof: DeletionProof) async -> String? {
        do {
            try await backend.deleteAccount(proof)
            signOut()
            return nil
        } catch BackendError.invalidCredentials {
            return proof.password == nil ? "That code isn’t right or has expired. Ask for a new one." : "That password isn’t right."
        } catch {
            return (error as? BackendError)?.message ?? "Couldn’t reach Stór. Check your connection and try again."
        }
    }

    private func begin(_ session: AuthSession) async {
        userEmail = session.email
        signInMethod = session.method
        hasCompletedSetup = session.hasCompletedSetup
        onboardingStep = 0
        loadState = .loading
        isAuthenticated = true
        await loadHousehold()
        resumeOnboarding()
    }

    /// Clears everything the account loaded; the server revoke is best-effort.
    func signOut() {
        let backend = backend
        Task { try? await backend.signOut() }
        session += 1
        pendingWrites = 0
        lastWrite = nil
        needsRefresh = false
        needsPlan = false
        loadState = .loaded
        restoreFailed = false
        isAuthenticated = false
        userEmail = ""
        signInMethod = .password
        hasCompletedSetup = false
        onboardingStep = 0
        snapshot = .empty
        plan = .empty(month: planMonth)
        addedTransactions = []
        syncError = nil
        authError = nil
        selectedTab = .home
        homePath = []
        focusedLesson = nil
        ledger = .joint
        feedFilter = nil
        selectedRecapID = nil
        cancelAddSpend()
    }

    // MARK: - Setup flow

    /// Welcome, household, bills and first plan.
    static let onboardingSteps = 4

    /// Setup that was interrupted carries on after the last step that was saved.
    private func resumeOnboarding() {
        let hasBills = !plan.bills.isEmpty
        let knowsYou = you.netPay > 0 || !you.name.isEmpty
        onboardingStep = knowsYou ? (hasBills ? 3 : 2) : (hasBills ? 1 : 0)
    }

    func advanceOnboarding() {
        if onboardingStep < Self.onboardingSteps - 1 {
            onboardingStep += 1
        } else {
            finishSetup()
        }
    }

    func retreatOnboarding() {
        if onboardingStep > 0 { onboardingStep -= 1 }
    }

    func finishSetup() {
        hasCompletedSetup = true
        // Not rolled back: being returned to setup mid-session would be worse than replaying it next sign-in.
        sync(failure: "Your setup couldn’t be saved, so you may see it again next time.", undo: {}) {
            try await $0.completeSetup()
        }
    }
}
