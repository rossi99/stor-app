import SwiftUI

/// The month as the budget sheet sets it out: payday's transfers, where the money goes, and the year ahead.
struct PlanView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.money) private var money
    /// Months from now; 0 shows this month's plan from app state.
    @State private var offset = 0
    @State private var browsed: BudgetPlan?
    @State private var failed = false
    @State private var showsSettings = false
    @State private var page = Page.payday

    private enum Page: String, CaseIterable { case payday = "Payday", money = "Where it goes", year = "Year ahead" }

    private var plan: BudgetPlan? { offset == 0 ? appState.plan : browsed }
    private var monthDate: Date { appState.month.adding(months: offset) }
    private var monthKey: String { BudgetPlan.key(for: monthDate) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ScreenTitle("Plan")
                Spacer()
                NavigationLink("Bills", value: Route.bills)
                    .storText(16, weight: .medium)
                    .foregroundStyle(Color.storAccent)
                    .frame(minWidth: 44, minHeight: 44)
                Button { showsSettings = true } label: {
                    Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44)
                }
                .foregroundStyle(Color.storAccent)
                .accessibilityLabel("Budget settings")
            }
            .screenInset()
            .padding(.top, Spacing.md)

            if !appState.hasPlan {
                ContentUnavailableView {
                    Label("No plan yet", systemImage: "calendar")
                } description: {
                    Text(appState.plan.income == 0 ? "Add everyone’s take-home pay in Household, and your bills, and the plan fills in."
                         : "Add your bills, and Stór works out what to move on payday and what each of you keeps.")
                } actions: {
                    NavigationLink(value: appState.plan.income == 0 ? Route.household : .bills) {
                        Text(appState.plan.income == 0 ? "Add take-home pay" : "Add your bills")
                            .storText(15, weight: .semibold)
                            .padding(.horizontal, 18)
                            .frame(minHeight: 44)
                            .foregroundStyle(Color.storBackground)
                            .background(Color.storAccent, in: Capsule())
                    }
                }
            } else {
                monthSwitcher.screenInset()
                SegmentedPill(options: Page.allCases, selection: $page, label: \.rawValue)
                    .screenInset()
                    .padding(.vertical, Spacing.sm)

                ScrollView {
                    VStack(alignment: .leading, spacing: Spacing.md) {
                        if let plan { content(plan) } else if failed {
                            EmptyCardNote(text: "This month couldn’t be loaded.")
                            Button("Try again") { Task { await browse() } }.frame(minHeight: 44)
                        } else {
                            ProgressView().frame(maxWidth: .infinity, minHeight: 200)
                        }
                    }
                    .screenInset()
                    .padding(.top, Spacing.xxs)
                    .padding(.bottom, Spacing.xl)
                }
                .scrollIndicators(.hidden)
                .refreshable { if offset == 0 { await appState.refresh() } else { await browse() } }
            }
        }
        .background(Color.storBackground)
        .sheet(isPresented: $showsSettings) { BudgetSettingsSheet(settings: appState.plan.settings) }
        // A changed bill or pay changes every month, so the browsed one reloads too.
        .task(id: "\(offset) \(appState.plan.hashValue)") { if offset != 0 { await browse() } }
    }

    private func browse() async {
        let key = monthKey
        if browsed?.month != key { browsed = nil }
        failed = false
        let loaded = await appState.loadPlan(month: key)
        guard key == monthKey, !Task.isCancelled else { return }
        if let loaded { browsed = loaded } else { failed = browsed == nil }
    }

    @ViewBuilder private func content(_ plan: BudgetPlan) -> some View {
        switch page {
        case .payday:
            incoming(plan)
            transfers(plan)
            cashAccounts(plan)
        case .money:
            whereItGoes(plan)
            split(plan)
            biggest(plan)
        case .year:
            forecast(plan)
        }
    }

    private func incoming(_ plan: BudgetPlan) -> some View {
        VStack(alignment: .leading, spacing: Spacing.lg) {
            VStack(alignment: .leading, spacing: 2) {
                MonoLabel("Coming in")
                Text(money(plan.income)).storDisplay(38).tracking(-0.6).foregroundStyle(Color.storInk)
                Text(appState.members.filter { $0.netPay > 0 }.map { "\($0.firstName) \(money($0.netPay))" }.joined(separator: " · "))
                    .storText(14).foregroundStyle(Color.storSecondaryLabel)
            }
            .accessibilityElement(children: .combine)
            FlowBar(rows: plan.flow)
            if plan.cashEach < 0 {
                Text("Bills and pots come to more than pay this month. Try a smaller pot, or a bill you can move.")
                    .storText(14).foregroundStyle(Color.storNegative)
            } else if let cap = plan.settings.cashCap, plan.addInvesting > 0 {
                Text("Cash is capped at \(money(cap)) each, so \(money(plan.addInvesting)) more goes to investing.")
                    .storText(14).foregroundStyle(Color.storSecondaryLabel)
            }
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .storCard()
    }

    private var monthSwitcher: some View {
        HStack {
            Button { offset -= 1 } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                .accessibilityLabel("Previous month")
            Spacer()
            VStack(spacing: 2) {
                Text(MonthCalendar.format(monthDate, "MMMM yyyy")).storText(17, weight: .semibold)
                if offset != 0 {
                    Button("Back to this month") { offset = 0 }.storText(13)
                }
            }
            Spacer()
            Button { offset += 1 } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                .accessibilityLabel("Next month")
        }
        .foregroundStyle(Color.storInk)
    }

    private func share(_ amount: Double, of plan: BudgetPlan) -> String {
        plan.income > 0 ? (amount / plan.income).percentInt : ""
    }

    @ViewBuilder private func transfers(_ plan: BudgetPlan) -> some View {
        if !plan.transfers.isEmpty {
            let done = plan.transfers.filter(\.done).count
            LabelledCard(label: "Payday transfers", trailingText: "\(done) of \(plan.transfers.count) done") {
                VStack(spacing: 0) {
                    ProgressTrack(fraction: Double(done) / Double(plan.transfers.count))
                        .padding(.bottom, Spacing.sm)
                    ForEach(plan.transfers) { transfer in
                        Button { toggle(transfer, in: plan) } label: {
                            HStack(spacing: Spacing.sm) {
                                Image(systemName: transfer.done ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(transfer.done ? Color.storPositive : Color.storTertiaryLabel)
                                Text(appState.title(of: transfer, hub: plan.hub)).storText(14).foregroundStyle(Color.storInk)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                MonoText(money(transfer.amount), size: 13)
                            }
                            .frame(minHeight: 44)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(transfer.done ? .isSelected : [])
                    }
                    Text(plan.stays < 0
                         ? "\(appState.member(plan.hub).firstName) is short by \(money(-plan.stays))"
                         : "\(appState.member(plan.hub).firstName) keeps \(money(plan.stays)) as cash")
                        .storText(13)
                        .foregroundStyle(plan.stays < 0 ? Color.storNegative : Color.storSecondaryLabel)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, Spacing.xs)
                }
            }
        }
    }

    private func toggle(_ transfer: BudgetPlan.Transfer, in plan: BudgetPlan) {
        appState.setTransfer(transfer.key, done: !transfer.done, month: plan.month)
        if offset != 0, let i = browsed?.transfers.firstIndex(where: { $0.key == transfer.key }) {
            browsed?.transfers[i].done.toggle()
        }
    }

    @ViewBuilder private func whereItGoes(_ plan: BudgetPlan) -> some View {
        if !plan.groups.isEmpty {
            let largest = plan.groups.map(\.amount).max() ?? 1
            LabelledCard(label: "Where the money goes") {
                VStack(spacing: Spacing.sm) {
                    ForEach(plan.groups) { row in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(row.name).storText(14)
                                Spacer()
                                MonoText("\(money(row.amount)) · \(share(row.amount, of: plan))", size: 12)
                            }
                            ProgressTrack(fraction: row.amount / largest)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    @ViewBuilder private func split(_ plan: BudgetPlan) -> some View {
        if !plan.split.isEmpty && plan.income > 0 {
            LabelledCard(label: "50/30/20 check") {
                VStack(spacing: Spacing.md) {
                    ForEach(plan.split) { row in
                        let tint: Color = switch row.status {
                        case .over: .storNegative
                        case .left: .storAccent
                        case .spare: .storPositive
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(Self.plainName(row.category)).storText(15, weight: .semibold)
                                Spacer()
                                Text(status(row)).storText(13).foregroundStyle(tint)
                            }
                            ProgressTrack(fraction: row.actual > 0 ? row.using / row.actual : 1, fill: tint)
                            MonoText("Using \(money(row.using)) of \(money(row.actual)) · target \(money(row.allocated))",
                                     size: 11, color: .storTertiaryLabel)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Text("If needs run over, wants shrink to cover them. Anything wants don’t use is there for saving.")
                        .storText(12).foregroundStyle(Color.storSecondaryLabel)
                }
            }
        }
    }

    private static func plainName(_ category: Bill.Category) -> String {
        switch category {
        case .essential: "Needs"
        case .discretionary: "Wants"
        case .saving: "Saving"
        }
    }

    private func status(_ row: BudgetPlan.Split) -> String {
        switch row.status {
        case .over: "\(money(row.difference)) over"
        case .left: "\(money(row.difference)) left"
        case .spare: "\(money(row.difference)) spare"
        }
    }

    @ViewBuilder private func biggest(_ plan: BudgetPlan) -> some View {
        if !plan.biggest.isEmpty {
            LabelledCard(label: "Biggest bills") {
                VStack(spacing: Spacing.xs) {
                    ForEach(plan.biggest) { bill in
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(bill.name).storText(14)
                                MonoText(bill.group, size: 11, color: .storTertiaryLabel)
                            }
                            Spacer()
                            MonoText(money(bill.amount), size: 13)
                        }
                        .frame(minHeight: 40)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    @ViewBuilder private func cashAccounts(_ plan: BudgetPlan) -> some View {
        if !plan.cashAccounts.isEmpty && plan.income > 0 {
            LabelledCard(label: "What each of you keeps") {
                VStack(spacing: Spacing.sm) {
                    ForEach(plan.cashAccounts) { account in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(appState.member(account.ledger).displayName).storText(14, weight: .semibold)
                                MonoText(account.personalBills > 0 ? "\(money(account.allowance)) less \(money(account.personalBills)) of personal bills" : "Free to spend or save",
                                         size: 11, color: .storTertiaryLabel)
                            }
                            Spacer()
                            MonoText(money(account.left), size: 13,
                                     color: account.left < 0 ? .storNegative : .storInk)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    @ViewBuilder private func forecast(_ plan: BudgetPlan) -> some View {
        if !plan.forecast.isEmpty && plan.income > 0 {
            LabelledCard(label: "Bills over the next 12 months") {
                YearChart(forecast: plan.forecast)
            }
            LabelledCard(label: "Month by month") {
                VStack(spacing: 0) {
                    ForEach(Array(plan.forecast.enumerated()), id: \.element.id) { index, month in
                        RowSeparator(isVisible: index > 0)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(forecastMonth(month.month)).storText(14, weight: .semibold)
                                Spacer()
                                MonoText("\(money(month.cashEach)) each\(month.isShort ? ", short" : "")", size: 12,
                                         color: month.isShort ? .storNegative : .storInk)
                            }
                            MonoText("Bills \(money(month.bills)) · pots \(money(month.potsAndSavings)) · invest \(money(month.addInvesting))",
                                     size: 11, color: .storTertiaryLabel)
                            if !month.extraBills.isEmpty {
                                Text("Also: \(month.extraBills.joined(separator: ", "))")
                                    .storText(12).foregroundStyle(Color.storSecondaryLabel)
                            }
                        }
                        .padding(.vertical, Spacing.xs)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func forecastMonth(_ key: String) -> String {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2 else { return key }
        return "\(Lesson.monthName(key)) \(parts[0])"
    }
}

#if DEBUG
#Preview {
    NavigationStack { PlanView() }.environment(AppState.preview)
}
#endif
