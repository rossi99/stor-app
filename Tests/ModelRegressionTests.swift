import Foundation

@main
struct ModelRegressionTests {
    @MainActor static func main() async {
        var checks = 0
        func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
            precondition(condition(), message)
            checks += 1
        }
        func close(_ left: Double, _ right: Double) -> Bool { abs(left - right) < 0.000_001 }

        var draft = SpendDraft()
        for key in [SpendDraft.Key.digit("1"), .digit("2"), .decimalPoint, .digit("3"), .digit("4")] {
            draft.apply(key)
        }
        expect(draft.entry == "12.34", "Keypad must enter pounds and pennies")
        draft.apply(.digit("5"))
        expect(draft.entry == "12.34", "A third decimal place must be rejected")
        draft.apply(.decimalPoint)
        expect(draft.entry == "12.34", "A second separator must be rejected")
        draft.apply(.delete)
        expect(draft.entry == "12.3", "Delete removes the last character")
        for invalid in ["", "0", "-1", "1.234", "1.2.3", "abc", "nan", "inf", "1000000", "1e4"] {
            draft.entry = invalid
            expect(!draft.isValid, "Reject invalid entry: \(invalid)")
        }
        for (input, amount) in [("12,34", 12.34), (".50", 0.5), ("999999.99", 999999.99), ("0.01", 0.01)] {
            draft.entry = input
            expect(draft.isValid && close(draft.amount, amount), "Accept valid amount: \(input)")
        }
        for pennies in [1, 3, 99, 100, 12345] {
            draft.entry = String(format: "%.2f", Double(pennies) / 100)
            for share in 0...100 {
                draft.splitPercent = share
                expect(close(draft.yourAmount + draft.partnerAmount, draft.amount), "Split must conserve every penny")
                expect(draft.yourAmount >= 0 && draft.partnerAmount >= 0, "Shares must not be negative")
            }
        }
        draft.paidBy = .partner
        draft.merchant = "  Coffee shop  "
        expect(draft.asTransaction().actor == .partner, "Joint expenses retain the selected payer")
        expect(draft.asTransaction().title == "Coffee shop", "Merchant is trimmed and retained")

        // A mid-month clock keeps every sample spend inside the plan's month, whatever day the checks run.
        let noon = MonthCalendar(date: Date()).date(onDay: 15)
        func spend(_ amount: Double, _ category: String, on ledger: Ledger = .joint, date: Date? = nil) -> Transaction {
            var d = SpendDraft(); d.entry = "\(amount)"; d.category = category; d.ledger = ledger
            return d.asTransaction(date: date ?? noon)
        }
        var household0 = MockData.snapshot
        household0.transactions = [spend(100, "groceries"), spend(20, "Health"), spend(30, "Other", on: .you),
                                   spend(500, "Groceries", date: MonthCalendar(date: noon).adding(months: -1))]
        let state = AppState(snapshot: household0, plan: MockData.plan, clock: { noon })
        state.ledger = .joint
        let groceries = { state.pots.first { $0.name == "Groceries" }! }
        expect(groceries().budget == 520 && close(groceries().spent, 100), "A pot counts this month's joint spending in its name, whatever its case")
        expect(state.pots.first { $0.name == "Fuel" }?.budget == 140, "A weekly pot is worth four weeks, as in the plan")
        expect(close(state.unplannedSpending, 20), "Joint spending outside the pots stays visible")
        expect(close(state.safeToSpend.planned, 820) && close(state.safeToSpend.remaining, 700), "What's left is the pots less all joint spending")
        let initialBalance = state.safeToSpend.remaining
        state.openAddSpend()
        state.draft.entry = "12.34"
        state.draft.category = "Groceries"
        state.commitSpend()
        expect(state.addedTransactions.count == 1, "Commit adds exactly one transaction")
        expect(close(state.safeToSpend.remaining, initialBalance - 12.34), "Safe-to-spend must reflect the expense")
        expect(close(groceries().spent, 112.34), "Correct pot updates")
        expect(state.selectedTab == .spending && !state.isAddingSpend, "Commit reveals the saved entry")
        state.commitSpend()
        expect(state.addedTransactions.count == 1, "A reset draft must not create a duplicate")

        state.ledger = .you
        expect(close(state.safeToSpend.remaining, 632), "Personal safe to spend is plan cash less personal bills and spending")
        expect(state.safeToSpend.perDay(daysLeft: 10) == 63, "The daily figure rounds down")
        expect(close(state.safeToSpend(for: .partner).remaining, 369), "Someone else's spending counts from the total the server sends")
        state.openAddSpend()
        expect(state.draft.ledger == .you, "New spend starts in the selected ledger")
        state.draft.entry = "0.01"
        state.draft.category = "Other"
        state.commitSpend()
        expect(close(state.safeToSpend.remaining, 631.99), "Personal expense reduces its own balance")
        state.openAddSpend()
        state.draft.entry = "40"
        state.cancelAddSpend()
        expect(state.addedTransactions.count == 2, "Cancelling must not change the ledger")
        state.draft.entry = "-30"
        state.commitSpend()
        expect(state.addedTransactions.count == 2, "Invalid spending must never commit")
        expect(state.categories(for: .joint).prefix(3) == ["Eating out", "Fuel", "Groceries"]
               && state.categories(for: .joint).filter { $0 == "Groceries" }.count == 1, "Joint spends offer the plan's pots first, once each")
        expect(state.categories(for: .you) == SpendDraft.categories, "Personal spends keep the standard categories")
        state.deleteSpend(state.allTransactions.first { $0.category == "groceries" }!)
        expect(close(groceries().spent, 12.34), "Deleting a spend gives the money back to its pot")
        let sams = spend(5, "Other", on: .partner)
        state.addedTransactions.append(sams)
        state.deleteSpend(sams)
        expect(state.addedTransactions.contains(sams), "Another person's spend can't be deleted")
        state.addedTransactions.removeAll { $0.id == sams.id }
        state.addedTransactions.append(spend(900, "Eating out"))
        expect(state.pots.first?.name == "Eating out" && state.pots[0].isOver && state.safeToSpend(for: .joint).remaining < 0, "An overspent pot comes first")
        expect(state.safeToSpend(for: .joint).perDay(daysLeft: 10) == nil, "No daily figure once the money is gone")
        state.addedTransactions.removeLast()
        expect(Envelope(name: "Other", spent: 1, budget: 0).fraction == 1, "Unbudgeted spending must not show an empty track")
        expect(close(state.plan.flow.reduce(0) { $0 + $1.amount }, state.plan.income), "Every pound of pay has a place in the plan")
        let september = MonthCalendar(date: Calendar(identifier: .gregorian)
            .date(from: DateComponents(year: 2026, month: 9, day: 14))!)
        expect(september.startOffset == 1, "September 2026 starts in Tuesday's column")
        expect(september.daysLeft == 17 && september.monthName == "September", "Month facts come from the date")
        state.feedFilter = .partner
        state.ledger = .joint
        expect(state.filteredTransactions.isEmpty, "Sam starts with an empty ledger")
        state.openAddSpend(for: state.feedFilter)
        expect(state.draft.ledger == .you && state.spendableLedgers == [.you, .joint], "Someone with an account records their own spending")
        let everyone = state.members
        state.members = everyone.map { var member = $0; member.hasAccount = member.ledger == .you; return member }
        state.openAddSpend(for: state.feedFilter)
        expect(state.draft.ledger == .partner, "Expense entry follows the active ledger filter")
        state.members = everyone
        expect(!state.draft.hasContent, "A fresh draft can be dismissed freely")
        state.draft.entry = "0."
        expect(state.draft.hasContent, "Incomplete amount input must be protected from dismissal")
        state.draft.entry = ""
        state.draft.merchant = "Lunch"
        expect(state.draft.hasContent, "A note without an amount must be protected")
        state.draft.merchant = "  "
        expect(!state.draft.hasContent, "Whitespace alone is not meaningful work")

        let household = AppState()
        expect(household.householdSize == 2 && household.ledgers == [.you, .joint, .partner], "A new household is two people")
        household.ledger = .partner
        household.householdSize = 4
        expect(household.ledgers == [.you, .joint, .partner, .third, .fourth], "Growing adds ledgers in household order")
        household.openAddSpend(for: .joint)
        expect(!household.draft.showsSplit && household.draft.asTransaction().splitPercent == nil, "No you/partner split beyond two people")
        household.cancelAddSpend()
        household.householdSize = 5
        expect(household.householdSize == 4, "More than four people is refused")
        household.feedFilter = .fourth
        household.householdSize = 1
        expect(household.ledgers == [.you, .joint] && household.members.map(\.ledger) == [.you], "A household of one keeps only you and the pot")
        expect(household.ledger == .joint && household.feedFilter == nil, "Selections on a removed ledger fall back")
        household.householdSize = 0
        expect(household.householdSize == 1, "Fewer than one person is refused")

        let empty = AppState()
        expect(empty.safeToSpend.isEmpty && empty.pots.isEmpty && empty.lessons.isEmpty && !empty.hasPlan && empty.upcomingBills.isEmpty, "A new household has nothing to show")
        expect(empty.recap == nil && empty.snapshot.netWorth == nil, "A new household has no recap or net worth")
        expect(empty.name(for: .you) == "You" && empty.name(for: .partner) == "Partner", "Unnamed members read generically")
        expect(empty.you.possessive == "Your" && empty.partner.possessive == "Partner’s", "Possessives stay grammatical without names")
        empty.openAddSpend()
        empty.draft.entry = "12"
        empty.commitSpend()
        expect(close(empty.unplannedSpending, 12) && close(empty.safeToSpend.remaining, -12), "A spend with no pot is unplanned, not lost")
        expect(empty.transactionGroups.first?.label.hasPrefix("Today · ") == true, "A new spend groups under today")

        let goalDraft = GoalDraft(name: "  House deposit ", target: "20000", monthly: "250")
        expect(goalDraft.goal()?.name == "House deposit" && goalDraft.goal()?.saved == 0, "A goal trims its name and starts from nothing")
        for (target, monthly) in [("0", "250"), ("", "250"), ("abc", "250"), ("20000", ""), ("20000", "-5"), ("20000", "0")] {
            expect(GoalDraft(name: "Car", target: target, monthly: monthly).goal() == nil, "Reject goal \(target)/\(monthly)")
        }
        expect(GoalDraft(name: "  ", target: "100", monthly: "50").goal() == nil, "A goal needs a name")
        expect(GoalDraft(name: "Car", target: "100", monthly: "0", funding: .outside).goal() != nil, "A goal outside the plan can be paused")
        expect(empty.saveGoal(goalDraft) && empty.goals.count == 1 && empty.goals[0].monthsToGo == 80, "A valid goal is added")
        expect(empty.plan.bills.count == 1 && empty.plan.bills[0].kind == .saving && empty.plan.bills[0].id == empty.goals[0].billId,
               "A new goal brings its own savings pot into the plan")
        empty.adjustGoal(empty.goals[0].id, by: 50)
        expect(empty.goals[0].monthly == 300 && empty.plan.bills[0].amount == 300, "Adjusting a goal changes what payday sends to it")
        let pot = empty.plan.bills[0]
        expect(empty.fundingPots(for: "another").isEmpty && empty.fundingPots(for: empty.goals[0].id) == [pot], "A pot funds one goal only")
        expect(!empty.saveGoal(GoalDraft(name: "Car", target: "10", funding: .pot(pot.id))) && empty.goals.count == 1, "A taken pot is refused")
        var renamed = GoalDraft(empty.goals[0])
        renamed.saved = "20000"
        expect(empty.saveGoal(renamed) && empty.goals.count == 1 && empty.goals[0].saved == 20000 && empty.goals[0].monthsToGo == 0
               && empty.plan.bills.count == 1, "Editing a goal replaces it without another pot")
        var weeklyPot = BillDraft(pot)
        weeklyPot.schedule = .every(.weekly)
        empty.saveBill(weeklyPot)
        expect(!empty.canAdjust(empty.goals[0]) && empty.goals[0].monthly == 1200, "A weekly pot is changed from its bill")
        empty.deleteBill(pot)
        expect(empty.goals.count == 1 && empty.goals[0].billId == nil, "Deleting the pot keeps the goal")
        empty.deleteGoal(empty.goals[0])
        expect(empty.goals.isEmpty, "A goal can be deleted")
        empty.saveGoal(GoalDraft(name: "Trip", target: "100", monthly: "50"))
        empty.deleteGoal(empty.goals[0], withPot: true)
        expect(empty.goals.isEmpty && empty.plan.bills.isEmpty, "Deleting a goal can take its pot with it")

        let gbp = MoneyFormatter()
        let lessons = Lesson.all(plan: MockData.plan, goals: MockData.goals, money: gbp)
        expect(lessons.map(\.topic) == Lesson.Topic.allCases, "A full plan has every lesson")
        // Essentials: 2,242 of home bills, 520 of groceries, 35 × 52 ÷ 12 of fuel and 800 ÷ 12 of car bills.
        expect(close(MockData.plan.essentialsPerMonth, 2242 + 520 + 35 * 52 / 12 + 800 / 12), "Essentials spread yearly bills over the year")
        let topics = Dictionary(uniqueKeysWithValues: lessons.map { ($0.topic, $0) })
        expect(topics[.weekly]?.figure == "£140", "Weekly costs miss four weeks a year")
        expect(topics[.smallBills]?.figure == "£996" && topics[.smallBills]?.text.hasPrefix("Gym, Streaming and Music cost £83") == true, "Small bills add up over a year")
        expect(topics[.heavyMonth]?.text.contains("Putting £67 a month aside") == true && topics[.heavyMonth]?.isUrgent == false, "One-off bills are levelled over twelve months")
        expect(topics[.safetyNet]?.text.contains("£700 a month") == true, "The safety net compares with what is saved now")
        let net = Goal(id: "n", name: "safety net", saved: MockData.plan.essentialsPerMonth * 2, target: 9000, monthly: 0, note: "")
        expect(Lesson.all(plan: MockData.plan, goals: [net], money: gbp).first { $0.topic == .safetyNet }?.text.contains("2.0 months") == true,
               "A safety-net goal is measured in months of essentials")
        expect(Lesson.all(plan: .empty(month: "2027-01"), goals: [], money: gbp).isEmpty, "Nothing to teach from an empty plan")
        expect(!Lesson.all(plan: MockData.plan, goals: [], money: MoneyFormatter(privacyMode: true)).contains { $0.text.contains("£") || $0.figure.contains("£") },
               "Hidden balances stay hidden in lessons")
        var shortPlan = MockData.plan
        shortPlan.forecast[5] = .init(month: "2027-03", bills: 9000, potsAndSavings: 0, addInvesting: 0, cashEach: -10, extraBills: [])
        let shortLesson = Lesson.featured(Lesson.all(plan: shortPlan, goals: [], money: gbp), on: noon)
        expect(shortLesson?.isUrgent == true && shortLesson?.figure == "March", "A month that doesn't add up leads on Home")
        var cappedPlan = MockData.plan
        cappedPlan.forecast[1] = .init(month: "2027-01", bills: 10, potsAndSavings: 0, addInvesting: 0, cashEach: 500, extraBills: [])
        expect(!Lesson.all(plan: cappedPlan, goals: [], money: gbp).contains(where: \.isUrgent), "Cash under the cap is not pay falling short")
        expect(close(Lesson.futureValue(monthly: 100, yearlyRate: 0, years: 10), 12_000), "No growth is just what you paid in")
        expect(abs(Lesson.futureValue(monthly: 100, yearlyRate: 0.06, years: 10) - 16_387.93) < 0.01, "Growth compounds monthly")
        expect(Lesson.monthName("2027-12") == "December" && Lesson.monthName("2027-01") == "January", "Month keys read as names")

        func billDraft(_ name: String, _ amount: String, group: String = "Home") -> BillDraft {
            var d = BillDraft(); d.name = name; d.amount = amount; d.group = group; return d
        }
        expect(billDraft("Rent", "0").bill() == nil && billDraft("", "5").bill() == nil, "A bill needs a name and an amount")
        expect(billDraft("Rent", "900", group: " ").bill() == nil, "A joint bill needs a pot")
        var lonePot = billDraft("Groceries", "400", group: "")
        lonePot.kind = .pot
        expect(lonePot.bill()?.group == "Groceries", "A spending pot with no group is its own")
        var monthsOnly = billDraft("Car tax", "20", group: "Cars")
        monthsOnly.schedule = .specificMonths
        expect(monthsOnly.bill() == nil, "Specific months needs at least one month")
        monthsOnly.months = [9, 1]
        expect(monthsOnly.bill()?.months == [1, 9] && monthsOnly.bill()?.frequency == .monthly, "Specific months is a sorted monthly bill")
        var weekly = billDraft("Fuel", "60", group: "Fuel")
        weekly.schedule = .every(.weekly)
        weekly.months = [3]
        expect(weekly.bill()?.months == [] && weekly.bill()?.frequency == .weekly, "Months only travel with specific months")
        var cash = billDraft("Gym", "30", group: "")
        cash.paidFrom = .you
        cash.kind = .loan
        let gym = cash.bill()
        expect(gym?.group == "" && gym?.kind == .bill && gym?.category == .discretionary, "A cash-account bill drops pot, type and category")
        let feb = MonthCalendar(date: Calendar(identifier: .gregorian).date(from: DateComponents(year: 2027, month: 2, day: 10))!)
        var late = gym!
        late.dueDay = 31
        expect(Calendar(identifier: .gregorian).component(.day, from: late.dueDate(in: feb)!) == 28, "Day 31 lands on 28 Feb")
        late.dueDay = nil
        expect(late.dueDate(in: feb) == nil, "No due day, no date")

        var rent = billDraft("Council tax", "180")
        rent.dueDay = MonthCalendar.day(of: empty.month.date)
        expect(empty.saveBill(rent) && empty.plan.bills.count == 1, "A valid bill saves into the plan")
        expect(empty.upcomingBills.count == 1, "A bill due today is still upcoming")
        var edited = BillDraft(empty.plan.bills[0])
        edited.amount = "190"
        expect(empty.saveBill(edited) && empty.plan.bills.count == 1 && empty.plan.bills[0].amount == 190, "Saving the same id edits in place")
        expect(empty.saveBill(cash) && empty.billGroups.map(\.name) == ["Home", "Your cash account"], "Your cash-account bills group last")
        empty.deleteBill(empty.plan.bills[1])
        expect(empty.plan.bills.count == 1, "A deleted bill leaves the plan")
        expect(!empty.saveBudget(BudgetSettings(essentialPct: 50, discretionaryPct: 30, savingPct: 30, loanAllocation: 0)), "Targets must add up to 100")
        expect(empty.saveBudget(BudgetSettings(essentialPct: 60, discretionaryPct: 20, savingPct: 20, loanAllocation: 300, cashCap: 400))
               && empty.plan.settings.cashCap == 400, "Valid budget settings save")

        expect(HouseholdMember.initials(of: "Ana María Ruiz") == "AR" && HouseholdMember.initials(of: " sam ") == "S"
               && HouseholdMember.initials(of: "") == "", "Initials match the server's first-and-last rule")
        var person = MemberDraft(empty.you)
        expect(person.pay.isEmpty && person.netPay == 0 && person.isValid, "Blank pay counts as nothing yet")
        person.pay = "abc"
        expect(!person.isValid, "Unreadable pay is refused")
        person.pay = "3580"
        person.name = String(repeating: "a", count: 61)
        expect(!person.isValid, "Names stop at 60 characters")
        person.name = "  Ana Whitfield "
        expect(empty.canInvite && empty.saveMembers([person]) && empty.you.name == "Ana Whitfield"
               && empty.you.initials == "AW" && empty.you.netPay == 3580, "Saving a member updates name, initials and pay")
        expect(!empty.saveMembers([]) && !empty.saveMembers([{ var d = person; d.pay = "x"; return d }()]), "Invalid member edits never save")
        let joinError = await empty.joinHousehold(code: "ABCD-EFGH")
        expect(joinError == BackendError.notFound.message, "Offline, a join explains why it failed")

        await empty.signUp(email: "a@b.c", code: "12345678", password: "password1")
        empty.saveGoal(GoalDraft(name: "Car", target: "10", monthly: "1"))
        empty.selectedTab = .goals
        empty.feedFilter = .you
        empty.signOut()
        expect(!empty.isAuthenticated && empty.userEmail.isEmpty && !empty.hasCompletedSetup, "Sign-out returns to the gate")
        expect(empty.snapshot == .empty && empty.goals.isEmpty && empty.allTransactions.isEmpty, "Sign-out leaves nothing from the account")
        expect(empty.selectedTab == .home && empty.feedFilter == nil && empty.ledger == .joint, "The next account starts at home")

        func settle(_ condition: () -> Bool) async {
            for _ in 0..<200 where !condition() { try? await Task.sleep(nanoseconds: 5_000_000) }
        }
        let offline = AppState(backend: OfflineBackend(), snapshot: MockData.snapshot, plan: MockData.plan)
        offline.openAddSpend()
        offline.draft.entry = "5"
        offline.commitSpend()
        await settle { offline.syncError != nil }
        expect(offline.addedTransactions.isEmpty && offline.syncError != nil, "A refused spend rolls back and tells the user")
        offline.syncError = nil
        let monthly = offline.goals[0].monthly
        offline.adjustGoal(offline.goals[0].id, by: Goal.step)
        await settle { offline.syncError != nil }
        expect(offline.goals[0].monthly == monthly && offline.plan == MockData.plan, "A refused goal change rolls back")
        offline.syncError = nil
        offline.householdSize = 1
        await settle { offline.syncError != nil }
        expect(offline.members.map(\.ledger) == [.you, .partner], "A refused household size rolls back")
        offline.syncError = nil
        let goalCount = offline.goals.count
        offline.saveGoal(GoalDraft(name: "Car", target: "5000", monthly: "100"))
        await settle { offline.syncError != nil }
        expect(offline.goals.count == goalCount && offline.plan == MockData.plan, "A refused goal is removed with its pot")
        offline.syncError = nil
        offline.deleteGoal(offline.goals[0], withPot: true)
        await settle { offline.syncError != nil }
        expect(offline.goals.count == goalCount && offline.plan == MockData.plan, "A refused goal delete puts both back")
        offline.syncError = nil
        let spends = offline.allTransactions
        offline.deleteSpend(spends[0])
        expect(offline.allTransactions.count == spends.count - 1, "A deleted spend goes at once")
        await settle { offline.syncError != nil }
        expect(offline.allTransactions == spends, "A refused spend delete puts it back")
        offline.syncError = nil
        let named = offline.you.name
        offline.saveMembers([{ var d = MemberDraft(offline.you); d.name = "Someone else"; return d }()])
        await settle { offline.syncError != nil }
        expect(offline.you.name == named, "A refused name change rolls back")
        offline.syncError = nil
        offline.plan = MockData.plan
        let billCount = offline.plan.bills.count
        offline.saveBill({ var d = BillDraft(); d.name = "Gym"; d.amount = "30"; d.group = "Health"; return d }())
        await settle { offline.syncError != nil }
        expect(offline.plan.bills.count == billCount, "A refused bill is removed")
        offline.syncError = nil
        offline.deleteBill(offline.plan.bills[0])
        await settle { offline.syncError != nil }
        expect(offline.plan.bills.count == billCount, "A refused delete puts the bill back")
        offline.syncError = nil
        let tick = offline.plan.transfers[2]
        offline.setTransfer(tick.key, done: !tick.done, month: offline.plan.month)
        expect(offline.plan.transfers[2].done != tick.done, "A tick shows at once")
        await settle { offline.syncError != nil }
        expect(offline.plan.transfers[2].done == tick.done, "A refused tick rolls back")
        let name = offline.snapshot.name
        await offline.loadHousehold()
        expect(offline.loadState == .failed && offline.snapshot.name == name, "A failed load is not an empty household")
        await offline.signIn(email: "a@b.c", password: "secret")
        expect(!offline.isAuthenticated && offline.authError == BackendError.server(500).message, "A failed sign-in stays on the gate")
        let unchecked = await offline.lookUpEmail("a@b.c")
        expect(unchecked == nil && offline.authError == BackendError.server(500).message && !offline.isAuthenticating,
               "A failed email check explains why and stays on the email step")
        await offline.restoreSession()
        expect(!offline.isAuthenticated && !offline.isRestoring, "A session that can't be checked leaves the sign-in gate")

        // Bills already in the plan, recorded again as a spend.
        let planned = AppState(snapshot: household0, plan: MockData.plan, clock: { noon })
        let due = planned.plan.bills.first { $0.kind == .bill && !$0.isPersonal && $0.thisMonth > 0 }!
        func matching(_ amount: Double, _ merchant: String, on ledger: Ledger = .joint) -> Bill? {
            var d = SpendDraft(); d.entry = MoneyInput.entry(for: amount); d.merchant = merchant; d.ledger = ledger
            return planned.plannedBill(matching: d)
        }
        expect(matching(1.23, "\(due.name.uppercased()) payment")?.id == due.id, "A spend naming a planned bill is caught whatever its amount")
        expect(matching(due.amount, "")?.amount == due.amount, "A spend for a planned bill's exact amount is caught")
        expect(matching(1.23, "Corner shop") == nil && matching(1.23, "") == nil, "Everyday spending isn't questioned")
        expect(matching(1.23, "Groceries") == nil, "Spending from a pot is what the pot is for")
        expect(matching(1.23, due.name, on: .you) == nil, "A joint bill isn't set aside in your own account")

        // Bills brought in from a spreadsheet.
        let csv = """
        ,Groups,,,Frequency,Category
        ,Bill,Group,Amount,Frequency,Category,Months,This month
        ,Household & Utilities,,,,,,
        ,Rent,Household & utilities,"£1,234.50",Monthly,Essential,,"£1,234.50"
        ,Fuel top-up,Fuel,£60.00,Weekly,Essential,,£240.00
        ,Car tax,Cars,£20.00,Monthly,Essential,"Jan, sept",£0.00
        ,Car tax,Cars,£25.00,Monthly,Essential,,£25.00
        ,"The ""big"" loan",Loans & debts,£36.50,Monthly,Essential,,£36.50
        ,Window cleaner,Cars,£8.00,Fortnightly,Essential,,
        ,Mystery,Cars,,Monthly,Essential,,
        ,,,,,,Total:,"£1,577.62"
        ,Holiday,Savings pots,£364.00,Monthly,Discretionary,,£364.00
        ,Cash accounts,,,,,,
        ,Cash account,£400.00,£400.00,,,,
        ,Bill,Paid from,Amount,Frequency,Notes,Months,This month
        ,Console,Ana's cash account,£16.66,Monthly,,,£16.66
        ,Gym,Sam's cash account,£30.00,Monthly,,,£30.00
        """
        let imported = BillSheet(text: csv, existing: [], yourName: "Ana Whitfield")!
        let bills = imported.added.compactMap { $0.bill() }
        expect(bills.map(\.name) == ["Rent", "Fuel top-up", "Car tax", "Car tax", "The \"big\" loan", "Holiday", "Console"], "Headings, notes and totals aren't bills")
        expect(bills.map(\.kind) == [.bill, .pot, .bill, .bill, .loan, .saving, .bill], "A sheet's groups decide what each bill is")
        expect(bills[0].amount == 1234.5 && bills[1].frequency == .weekly && bills[2].months == [1, 9], "Amounts, timing and months are read as shown")
        expect(bills[5].group == "Holiday" && bills[5].category == .discretionary, "Each savings pot is its own transfer")
        expect(bills[6].paidFrom == .you && imported.skipped.map(\.name) == ["Window cleaner", "Mystery", "Gym"],
               "Your own bills come in, and anything left out is named")
        let again = BillSheet(text: csv.replacingOccurrences(of: "£25.00,Monthly", with: "£27.00,Monthly"), existing: bills, yourName: "Ana")!
        expect(again.added.isEmpty && again.unchanged == 6 && again.changed.map(\.was.id) == [bills[3].id]
               && again.drafts[0].bill()?.amount == 27, "Bringing a sheet in again updates bills instead of copying them")
        var own = bills[0]; own.dueDay = 3; own.category = .discretionary; own.group = "Flat"
        let updated = BillSheet(text: "Bill\tAmount\r\nrent\t1,300\r\nTotal\t1,300", existing: [own], yourName: "")!.changed[0].draft.bill()!
        expect(updated.id == own.id && updated.amount == 1300 && updated.dueDay == 3 && updated.group == "Flat" && updated.category == .discretionary,
               "Pasted cells update the amount and keep what was set in the app")
        expect(BillSheet(text: "Rent,900", existing: [], yourName: "") == nil, "A sheet without headings is refused")
        for bad in ["-5", "0", "lots", "1e3", "9999999"] {
            let sheet = BillSheet(text: "Bill,Amount\nRent,\(bad)", existing: [], yourName: "")!
            expect(sheet.drafts.isEmpty && sheet.skipped.count == 1, "An amount that can't be read is left out: \(bad)")
        }
        for (frequency, months, reads) in [("Quarterly", "Feb May Aug Nov", true), ("Yearly", "June", true), ("Weekly", "Jan", false),
                                           ("Quarterly", "Feb", false), ("Monthly", "Smarch", false), ("", "", true)] {
            let sheet = BillSheet(text: "Bill,Amount,Frequency,Months\nRent,5,\(frequency),\(months)", existing: [], yourName: "")!
            expect(sheet.added.count == (reads ? 1 : 0), "Timing \(frequency) \(months)")
        }

        // Overlapping loads and writes, against a server that answers when told to.
        let fake = FakeServer()
        fake.household = household0
        let live = AppState(backend: OfflineBackend(server: fake), plan: MockData.plan, clock: { noon })
        await live.signIn(email: "a@b.c", password: "secret")
        fake.isHeld = true
        let slow = Task { await live.refresh() }
        await settle { fake.calls.last == "loadHousehold" }
        live.signOut()
        fake.isHeld = false
        var second = HouseholdSnapshot.empty
        second.name = "Second"
        fake.household = second
        await live.signIn(email: "b@b.c", password: "secret")
        await slow.value
        expect(live.snapshot.name == "Second" && live.allTransactions.isEmpty, "A slow load never shows the last account to the next one")

        fake.household = household0
        fake.household.members = household0.members.map { var member = $0; member.hasAccount = member.ledger == .you; return member }
        await live.refresh()
        let kept = live.allTransactions[1], doomed = live.allTransactions[0]
        fake.failures["deleteSpend"] = BackendError.server(500)
        live.deleteSpend(doomed)
        live.openAddSpend(for: .partner)
        live.draft.entry = "20"
        live.commitSpend()
        expect(live.spent(from: .partner) == 306, "Someone else's spend counts at once")
        fake.household.ledgers = [LedgerSummary(ledger: .partner, spent: 306)]
        await settle { live.addedTransactions.isEmpty && live.allTransactions.contains(doomed) }
        expect(live.allTransactions.contains(doomed) && live.allTransactions.contains(kept), "A failed delete puts back only what the server still has")
        expect(live.spent(from: .partner) == 306, "Someone else's spend is not counted again once the server has it")
        expect(fake.calls.lastIndex(of: "deleteSpend")! < fake.calls.lastIndex(of: "addSpend")!, "Writes reach the server in the order they were made")
        fake.failures = [:]

        fake.calls = []
        fake.failures["createGoal"] = URLError(.networkConnectionLost)
        live.syncError = nil
        live.saveGoal(GoalDraft(name: "Car", target: "100", monthly: "10"))
        await settle { live.syncError != nil }
        expect(!fake.calls.contains("deleteBill"), "A lost reply never deletes the pot of a goal that may exist")
        fake.failures["createGoal"] = BackendError.server(400)
        live.syncError = nil
        live.saveGoal(GoalDraft(name: "Car", target: "100", monthly: "10"))
        await settle { live.syncError != nil }
        expect(fake.calls.contains("deleteBill"), "A refused goal takes its pot with it")
        fake.failures = [:]
        fake.calls = []
        live.snapshot.goals = [Goal(id: "g", name: "Car", saved: 5, target: 100, monthly: 50, note: "")]
        live.adjustGoal("g", by: Goal.step)
        await settle { !fake.calls.isEmpty }
        expect(fake.calls.first == "setGoalMonthly", "Nudging a goal never resends what's saved")

        let expired = AppState(backend: OfflineBackend(failure: .invalidCredentials), snapshot: MockData.snapshot)
        expired.isAuthenticated = true
        expired.openAddSpend()
        expired.draft.entry = "5"
        expired.commitSpend()
        await settle { !expired.isAuthenticated }
        expect(!expired.isAuthenticated && expired.authError == "Your session has ended. Sign in again."
               && expired.snapshot == .empty, "A rejected session returns to the gate instead of failing every save")
        let deleteFailure = await offline.deleteAccount(DeletionProof(password: "x"))
        expect(deleteFailure == BackendError.server(500).message, "A failed deletion explains why")
        let wrong = await AppState(backend: OfflineBackend(failure: .invalidCredentials)).deleteAccount(DeletionProof(password: "x"))
        expect(wrong == "That password isn’t right.", "A wrong password is named as such")
        let stale = await AppState(backend: OfflineBackend(failure: .invalidCredentials)).deleteAccount(DeletionProof(code: "123456"))
        expect(stale == "That code isn’t right or has expired. Ask for a new one.", "A rejected emailed code doesn't blame a password")
        let tooSoon = await AppState(backend: OfflineBackend(failure: .tooManyAttempts)).requestDeletionCode()
        expect(tooSoon == BackendError.tooManyAttempts.message, "Asking for a code again too soon says to wait")
        let noEmail = await AppState(backend: OfflineBackend(failure: .server(503))).requestDeletionCode()
        expect(noEmail?.contains("can’t send emails") == true, "A server with no email says so")
        let noMail = AppState(backend: OfflineBackend(failure: .server(503)))
        let asked = await noMail.requestCode(for: "a@b.c", isNew: false)
        expect(!asked && noMail.authError?.contains("can’t send emails") == true, "A reset with no mail server says so")
        let hasty = AppState(backend: OfflineBackend(failure: .tooManyAttempts))
        let stillOut = await hasty.requestCode(for: "a@b.c", isNew: true)
        expect(stillOut && hasty.authError?.contains("sent recently") == true, "Asking too soon still lets the last code be entered")
        let badCode = AppState(backend: OfflineBackend(failure: .invalidCredentials))
        await badCode.resetPassword(email: "a@b.c", code: "1", password: "password1")
        expect(badCode.authError?.contains("code isn’t right") == true && !badCode.isAuthenticated, "A wrong code isn't blamed on the password")
        await badCode.restoreSession()
        expect(!badCode.restoreFailed, "A refused session goes back to sign-in")
        let unreachable = AppState(backend: OfflineBackend(failure: .server(500)))
        await unreachable.restoreSession()
        expect(unreachable.restoreFailed && !unreachable.isAuthenticated, "Not reaching the server isn't being signed out")
        unreachable.signOut()
        expect(!unreachable.restoreFailed, "Signing out leaves the retry screen")

        for (name, hasBills, step) in [("", false, 0), ("", true, 1), ("Ana", false, 2), ("Ana", true, 3)] {
            var saved = HouseholdSnapshot.empty
            saved.members = [HouseholdMember(ledger: .you, name: name, initials: "", role: "owner", netPay: 0)]
            let resumed = AppState(backend: LocalBackend(snapshot: saved, plan: hasBills ? MockData.plan : nil))
            await resumed.signUp(email: "a@b.c", code: "12345678", password: "password1")
            expect(!resumed.hasCompletedSetup && resumed.onboardingStep == step, "Interrupted setup resumes at step \(step)")
        }
        let sent = await AppState().requestDeletionCode()
        expect(sent == nil, "A code that goes out reports no error")
        let local = AppState()
        local.isAuthenticated = true
        let deleted = await local.deleteAccount(DeletionProof(password: "password1"))
        expect(deleted == nil && !local.isAuthenticated, "Deleting the account signs out")
        await local.signIn(provider: .apple, idToken: "t")
        expect(local.isAuthenticated && local.signInMethod == .apple, "Apple sign-in remembers how to confirm deletion")
        local.signOut()
        expect(local.signInMethod == .password, "Signing out forgets the sign-in method")
        await local.restoreSession()
        expect(!local.isAuthenticated && !local.isRestoring, "Nothing saved means signing in")
        await local.signUp(email: "a@b.c", code: "12345678", password: "password1")
        expect(local.isAuthenticated && !local.hasCompletedSetup && local.loadState == .loaded, "Sign-up continues into setup")

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        let tokens = MemoryTokenStore()
        let http = HTTPBackend(baseURL: URL(string: "https://stor.test/v1")!, session: URLSession(configuration: configuration), tokens: tokens)
        let nothing = try! await http.restoreSession()
        expect(nothing == nil, "With no saved token there is nothing to restore")
        StubProtocol.body = Data(#"{"email":"a@b.c","hasCompletedSetup":true,"token":"abc","method":"password"}"#.utf8)
        let session = try! await http.signIn(email: "a@b.c", password: "secret")
        expect(session.hasCompletedSetup && StubProtocol.last?.url?.path == "/v1/auth/sign-in", "Sign-in posts to the contract path")
        expect(tokens.token == "abc", "Sign-in keeps the token for the next launch")
        let relaunched = HTTPBackend(baseURL: URL(string: "https://stor.test/v1")!, session: URLSession(configuration: configuration), tokens: tokens)
        StubProtocol.body = Data(#"{"email":"a@b.c","hasCompletedSetup":true,"method":"password"}"#.utf8)
        let restored = try! await relaunched.restoreSession()
        expect(restored?.email == "a@b.c" && StubProtocol.last?.url?.path == "/v1/auth/session"
               && StubProtocol.last?.value(forHTTPHeaderField: "Authorization") == "Bearer abc", "A relaunch checks the saved token")
        expect(StubProtocol.last?.url?.query == nil, "Credentials never travel in the URL")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        StubProtocol.body = try! encoder.encode(MockData.snapshot)
        let loaded = try! await http.loadHousehold()
        expect(StubProtocol.last?.value(forHTTPHeaderField: "Authorization") == "Bearer abc", "Requests carry the session token")
        expect(loaded.transactions.count == MockData.transactions.count && loaded.accountGroups.count == 4, "The snapshot round-trips through JSON")
        expect(loaded.netWorth?.series.count == NetWorthRange.allCases.count, "Net-worth series decode per range")
        StubProtocol.body = try! encoder.encode(HouseholdSnapshot.empty)
        let blank = try! await http.loadHousehold()
        expect(blank == .empty, "The empty household round-trips through JSON")
        for (status, expected) in [(401, BackendError.invalidCredentials), (409, .emailTaken), (503, .server(503))] {
            StubProtocol.status = status
            do {
                _ = try await http.loadHousehold()
                expect(false, "A \(status) must throw")
            } catch {
                expect(error as? BackendError == expected, "A \(status) maps to its error")
            }
        }
        StubProtocol.status = 200
        expect(tokens.token == nil, "A rejected token is forgotten")
        StubProtocol.body = Data(#"{"email":"a@b.c","hasCompletedSetup":true,"token":"abc","method":"password"}"#.utf8)
        _ = try! await http.signIn(email: "a@b.c", password: "secret")
        StubProtocol.body = try! encoder.encode(HouseholdSnapshot.empty)
        var bodies: [String: Data] = [:]
        StubProtocol.onRequest = { request in
            let body = request.httpBodyStream.map { stream -> Data in
                stream.open(); defer { stream.close() }
                var data = Data(), buffer = [UInt8](repeating: 0, count: 4096)
                while stream.hasBytesAvailable { let n = stream.read(&buffer, maxLength: buffer.count); if n <= 0 { break }; data.append(buffer, count: n) }
                return data
            } ?? request.httpBody ?? Data()
            bodies["\(request.httpMethod!) \(request.url!.path)"] = body
        }
        try! await http.setHouseholdSize(3)
        let sizeBody = try! JSONSerialization.jsonObject(with: bodies["PUT /v1/household/size"]!) as! [String: Any]
        expect(sizeBody["size"] as? Int == 3, "Household size travels as {size}")
        bodies = [:]
        try! await http.createGoal(GoalDraft(name: "Car", target: "10", monthly: "1").goal()!)
        try! await http.updateGoal(Goal(id: "g1", name: "Car", saved: 5, target: 10, monthly: 1, note: "", billId: "b1"))
        try! await http.setGoalMonthly(id: "g1", monthly: 60)
        try! await http.deleteGoal(id: "g1")
        try! await http.deleteSpend(id: "t1")
        var b1 = billDraft("Rent", "900")
        b1.id = "b1"
        b1.dueDay = 28
        try! await http.saveBill(b1.bill()!)
        expect(Set(bodies.keys) == ["POST /v1/goals", "PUT /v1/goals/g1", "PUT /v1/goals/g1/monthly", "DELETE /v1/goals/g1", "DELETE /v1/transactions/t1", "PUT /v1/bills/b1"], "Writes use the contract paths")
        let goalBody = try! JSONSerialization.jsonObject(with: bodies["PUT /v1/goals/g1"]!) as! [String: Any]
        expect(goalBody["billId"] as? String == "b1" && goalBody["saved"] as? Double == 5, "A goal travels whole, with the pot that funds it")
        let billBody = try! JSONSerialization.jsonObject(with: bodies["PUT /v1/bills/b1"]!) as! [String: Any]
        expect(billBody["id"] as? String == "b1" && billBody["dueDay"] as? Int == 28 && billBody["paidFrom"] as? String == "joint"
               && billBody["kind"] as? String == "bill" && billBody["frequency"] as? String == "monthly", "Bills travel in the contract's shape")
        try! await http.deleteBill(id: "b1")
        try! await http.setTransfer(month: "2027-01", key: "pot:Home", done: true)
        let tickBody = try! JSONSerialization.jsonObject(with: bodies["PUT /v1/plan/transfers"]!) as! [String: Any]
        expect(bodies["DELETE /v1/bills/b1"] != nil && tickBody["key"] as? String == "pot:Home" && tickBody["done"] as? Bool == true,
               "Deletes and ticks use the contract paths")
        try! await http.saveBudget(BudgetSettings(essentialPct: 50, discretionaryPct: 30, savingPct: 20, loanAllocation: 300, cashCap: nil))
        expect(bodies["PUT /v1/household/budget"] != nil, "Budget settings use the contract path")
        StubProtocol.body = try! encoder.encode(MockData.plan)
        let fetched = try! await http.loadPlan(month: "2027-01")
        expect(StubProtocol.last?.url?.path == "/v1/plan" && StubProtocol.last?.url?.query == "month=2027-01"
               && fetched == MockData.plan, "The plan loads by month and round-trips through JSON")
        StubProtocol.body = Data(#"{"month":"2027-01","hub":"partner","settings":{"essentialPct":50,"discretionaryPct":30,"savingPct":20,"loanAllocation":0,"cashCap":null},"income":0,"loanRepayments":0,"loanOverpay":0,"fixedInvesting":0,"addInvesting":0,"billsAndPots":0,"cashEach":0,"stays":0,"bills":[{"id":"x","name":"Tax","group":"Car","kind":"bill","category":"essential","amount":20,"frequency":"monthly","months":[1],"paidFrom":"joint","dueDay":null,"meta":"","isEstimated":false,"thisMonth":20}],"groups":[],"transfers":[{"key":"pay:1","kind":"payIn","ledger":"partner","amount":5,"done":false}],"split":[],"biggest":[],"cashAccounts":[],"forecast":[]}"#.utf8)
        let server = try! await http.loadPlan(month: "2027-01")
        expect(server.hub == .partner && server.settings.cashCap == nil && server.bills[0].dueDay == nil
               && server.transfers[0].group == nil, "Server plans decode nulls and missing keys")
        bodies = [:]
        try! await http.saveMembers([MemberProfile(ledger: .partner, name: "Sam", netPay: 2182.5)])
        let membersBody = try! JSONSerialization.jsonObject(with: bodies["PUT /v1/household/members"]!) as! [[String: Any]]
        expect(membersBody.first?["ledger"] as? String == "partner" && membersBody.first?["netPay"] as? Double == 2182.5, "Members travel as [{ledger, name, netPay}]")
        StubProtocol.body = Data(#"{"code":"ABCD-EFGH","expiresAt":"2026-11-28T12:00:00Z"}"#.utf8)
        let code = try! await http.createInvite()
        expect(code.code == "ABCD-EFGH" && StubProtocol.last?.url?.path == "/v1/household/invites", "An invite decodes its code and expiry")
        StubProtocol.body = Data(#"{"email":"a@b.c","hasCompletedSetup":true,"method":"password"}"#.utf8)
        let joined = try! await http.joinHousehold(code: "abcd efgh")
        let joinBody = try! JSONSerialization.jsonObject(with: bodies["POST /v1/household/join"]!) as! [String: Any]
        expect(joined.hasCompletedSetup && joinBody["code"] as? String == "abcd efgh", "Joining sends the code as typed")
        for (status, expected) in [(404, BackendError.notFound), (409, .householdUnavailable)] {
            StubProtocol.status = status
            do { _ = try await http.joinHousehold(code: "x"); expect(false, "A \(status) join must throw") }
            catch { expect(error as? BackendError == expected, "A \(status) join maps to its own message") }
        }
        StubProtocol.status = 409
        do { _ = try await http.createInvite(); expect(false, "A full household must throw") }
        catch { expect(error as? BackendError == .householdFull, "A 409 invite means nobody's seat is free") }
        StubProtocol.status = 429
        do { _ = try await http.signIn(email: "a@b.c", password: "x"); expect(false, "A 429 must throw") }
        catch { expect(error as? BackendError == .tooManyAttempts, "A 429 asks the user to wait") }
        StubProtocol.status = 200
        StubProtocol.body = try! encoder.encode(HouseholdSnapshot.empty)
        try! await http.signOut()
        expect(StubProtocol.last?.url?.path == "/v1/auth/sign-out"
               && StubProtocol.last?.value(forHTTPHeaderField: "Authorization") == "Bearer abc", "Sign-out revokes the current token")
        expect(tokens.token == nil, "Sign-out forgets the saved token")
        StubProtocol.body = Data(#"{"email":"a@b.c","hasCompletedSetup":true,"token":"abc","method":"password"}"#.utf8)
        _ = try! await http.signIn(email: "a@b.c", password: "secret")
        StubProtocol.status = 401
        do {
            try await http.deleteAccount(DeletionProof(password: "x"))
            expect(false, "A rejected deletion must throw")
        } catch {
            expect(error as? BackendError == .invalidCredentials && tokens.token == "abc",
                   "A rejected deletion proof keeps the session so the user can try again")
        }
        StubProtocol.status = 200
        bodies = [:]
        try! await http.deleteAccount(DeletionProof(password: "secret"))
        let deleteBody = try! JSONSerialization.jsonObject(with: bodies["DELETE /v1/auth/account"]!) as! [String: Any]
        expect(deleteBody as? [String: String] == ["password": "secret"] && tokens.token == nil, "Deleting sends only the password and forgets the token")
        try! await http.requestSignUpCode(email: "a@b.c")
        expect(StubProtocol.last?.url?.path == "/v1/auth/sign-up/code", "A sign-up code is asked for before the account exists")
        try! await http.requestPasswordReset(email: "a@b.c")
        let resetAsk = try! JSONSerialization.jsonObject(with: bodies["POST /v1/auth/password/code"]!) as! [String: String]
        expect(resetAsk == ["email": "a@b.c"], "A password reset is asked for by email")
        StubProtocol.body = Data(#"{"email":"a@b.c","hasCompletedSetup":true,"token":"new","method":"password"}"#.utf8)
        _ = try! await http.resetPassword(email: "a@b.c", code: "12345678", password: "password2")
        let resetBody = try! JSONSerialization.jsonObject(with: bodies["POST /v1/auth/password"]!) as! [String: String]
        expect(resetBody == ["email": "a@b.c", "code": "12345678", "password": "password2"] && tokens.token == "new",
               "Resetting sends the code and new password, and keeps the new session")
        _ = try! await http.signUp(email: "a@b.c", code: "12345678", password: "password1")
        let signUpBody = try! JSONSerialization.jsonObject(with: bodies["POST /v1/auth/sign-up"]!) as! [String: String]
        expect(signUpBody == ["email": "a@b.c", "code": "12345678", "password": "password1"], "Sign-up proves the email with its code")
        try! await http.signOut()
        for (reply, expected) in [("none", EmailAccount.new), ("password", .existing(.password)), ("google", .existing(.google))] {
            StubProtocol.body = Data(#"{"method":"\#(reply)"}"#.utf8)
            let account = try! await http.lookUpEmail("a@b.c")
            let lookupBody = try! JSONSerialization.jsonObject(with: bodies["POST /v1/auth/email"]!) as! [String: String]
            expect(account == expected && lookupBody == ["email": "a@b.c"], "An email check posts the email and reads \(reply)")
        }
        StubProtocol.body = Data(#"{"email":"x1@privaterelay.appleid.com","hasCompletedSetup":false,"token":"apl","method":"apple"}"#.utf8)
        let apple = try! await http.signIn(provider: .apple, idToken: "id-1")
        let providerBody = try! JSONSerialization.jsonObject(with: bodies["POST /v1/auth/provider"]!) as! [String: Any]
        expect(apple.method == .apple && tokens.token == "apl" && providerBody["provider"] as? String == "apple"
               && providerBody["idToken"] as? String == "id-1", "Provider sign-in posts the ID token and keeps the session")
        try! await http.requestDeletionCode()
        expect(bodies["POST /v1/auth/account/code"] != nil && StubProtocol.last?.value(forHTTPHeaderField: "Authorization") == "Bearer apl",
               "Asking for a code posts to the contract path with the session")
        try! await http.deleteAccount(DeletionProof(code: "123456"))
        let providerDelete = try! JSONSerialization.jsonObject(with: bodies["DELETE /v1/auth/account"]!) as! [String: Any]
        expect(providerDelete as? [String: String] == ["code": "123456"] && tokens.token == nil,
               "Deletion sends only the emailed code")

        expect(GoogleSignIn.challenge(for: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk") == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM",
               "PKCE matches RFC 7636's example")
        let google = GoogleSignIn(clientID: "123-abc.apps.googleusercontent.com")
        let authorize = URLComponents(url: google.authorizeURL, resolvingAgainstBaseURL: false)!.queryItems!
        let query = Dictionary(uniqueKeysWithValues: authorize.map { ($0.name, $0.value ?? "") })
        expect(google.redirectScheme == "com.googleusercontent.apps.123-abc"
               && query["redirect_uri"] == "com.googleusercontent.apps.123-abc:/oauthredirect"
               && query["code_challenge"] == GoogleSignIn.challenge(for: google.verifier) && query["code_challenge_method"] == "S256"
               && query["state"] == google.state && google.verifier.count == 43 && query["scope"] == "openid email", "Google is asked for a PKCE code back to the reversed client ID")
        let stub = URLSession(configuration: configuration)
        do {
            _ = try await google.idToken(from: URL(string: "com.googleusercontent.apps.123-abc:/oauthredirect?code=c1&state=forged")!, session: stub)
            expect(false, "A forged state must throw")
        } catch {
            expect(error as? BackendError == .invalidCredentials, "A redirect with another state is refused")
        }
        StubProtocol.body = Data(#"{"id_token":"google-id"}"#.utf8)
        let googleToken = try! await google.idToken(from: URL(string: "com.googleusercontent.apps.123-abc:/oauthredirect?code=c1&state=\(google.state)")!, session: stub)
        let exchange = String(data: bodies["POST /token"]!, encoding: .utf8)!
        expect(googleToken == "google-id" && exchange.contains("code_verifier=\(google.verifier)")
               && exchange.contains("code=c1"), "The code is swapped for an ID token with the PKCE verifier")
        StubProtocol.body = try! encoder.encode(HouseholdSnapshot.empty)
        _ = try! await http.loadHousehold()
        expect(StubProtocol.last?.value(forHTTPHeaderField: "Authorization") == nil, "Signed-out requests carry no token")
        print("Passed \(checks) model regression checks")
    }
}

@MainActor
final class FakeServer {
    var household = HouseholdSnapshot.empty
    var failures: [String: any Error] = [:]
    var calls: [String] = []
    var isHeld = false

    func reach(_ call: String) async throws {
        calls.append(call)
        let wasHeld = isHeld
        while wasHeld && isHeld { try await Task.sleep(nanoseconds: 1_000_000) }
        if let failure = failures[call] { throw failure }
    }
}

struct OfflineBackend: StorBackend {
    var failure = BackendError.server(500)
    var server: FakeServer?
    private func reach(_ call: String = #function) async throws {
        guard let server else { throw failure }
        try await server.reach(String(call.prefix { $0 != "(" }))
    }
    func signIn(email: String, password: String) async throws -> AuthSession { try await reach(); return AuthSession(email: email, hasCompletedSetup: true, method: .password) }
    func requestSignUpCode(email: String) async throws { throw failure }
    func signUp(email: String, code: String, password: String) async throws -> AuthSession { throw failure }
    func requestPasswordReset(email: String) async throws { throw failure }
    func resetPassword(email: String, code: String, password: String) async throws -> AuthSession { throw failure }
    func signIn(provider: SignInMethod, idToken: String) async throws -> AuthSession { throw failure }
    func lookUpEmail(_ email: String) async throws -> EmailAccount { throw failure }
    func loadHousehold() async throws -> HouseholdSnapshot {
        let answer = await server?.household
        try await reach()
        return answer!
    }
    func addSpend(_ spend: Transaction) async throws { try await reach() }
    func deleteSpend(id: String) async throws { try await reach() }
    func saveMembers(_ profiles: [MemberProfile]) async throws { throw failure }
    func createInvite() async throws -> Invite { throw failure }
    func joinHousehold(code: String) async throws -> AuthSession { throw failure }
    func updateGoal(_ goal: Goal) async throws { try await reach() }
    func setGoalMonthly(id: String, monthly: Double) async throws { try await reach() }
    func deleteGoal(id: String) async throws { try await reach() }
    func signOut() async throws { throw failure }
    func restoreSession() async throws -> AuthSession? { throw failure }
    func requestDeletionCode() async throws { throw failure }
    func deleteAccount(_ proof: DeletionProof) async throws { throw failure }
    func createGoal(_ goal: Goal) async throws { try await reach() }
    func saveBill(_ bill: Bill) async throws { try await reach() }
    func deleteBill(id: String) async throws { try await reach() }
    func loadPlan(month: String) async throws -> BudgetPlan { try await reach(); return MockData.plan }
    func setTransfer(month: String, key: String, done: Bool) async throws { throw failure }
    func saveBudget(_ settings: BudgetSettings) async throws { throw failure }
    func setTopUpDay(_ day: Int) async throws { throw failure }
    func setHouseholdSize(_ size: Int) async throws { throw BackendError.server(409) }
    func completeSetup() async throws { throw failure }
}

final class MemoryTokenStore: TokenStore, @unchecked Sendable {
    var token: String?
    func load() -> String? { token }
    func save(_ token: String?) { self.token = token }
}

final class StubProtocol: URLProtocol {
    nonisolated(unsafe) static var body = Data()
    nonisolated(unsafe) static var status = 200
    nonisolated(unsafe) static var last: URLRequest?
    nonisolated(unsafe) static var onRequest: (URLRequest) -> Void = { _ in }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        Self.last = request
        Self.onRequest(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: Self.status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.body)
        client?.urlProtocolDidFinishLoading(self)
    }
}
