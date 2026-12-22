import SwiftUI

/// The next payday transfer still to make, ticked off from Home.
struct PaydayCard: View {
    let next: BudgetPlan.Transfer
    @Environment(AppState.self) private var appState
    @Environment(\.money) private var money

    var body: some View {
        let plan = appState.plan
        let done = plan.transfers.filter(\.done).count
        VStack(alignment: .leading, spacing: Spacing.md) {
            CardHeader(label: "Payday · next move", trailingText: "\(done) of \(plan.transfers.count) done")

            VStack(alignment: .leading, spacing: 2) {
                Text(money(next.amount)).storDisplay(30).tracking(-0.45)
                Text(appState.title(of: next, hub: plan.hub)).storText(16)
            }
            .foregroundStyle(Color.storInk)
            .id(next.key)
            .transition(.push(from: .trailing))
            .accessibilityElement(children: .combine)

            ProgressTrack(fraction: Double(done) / Double(plan.transfers.count), height: TrackHeight.hero)
                .accessibilityHidden(true)

            AdaptiveStack(spacing: Spacing.sm) {
                Button { appState.setTransfer(next.key, done: true, month: plan.month) } label: {
                    Label("Moved it", systemImage: "checkmark")
                        .storText(15, weight: .semibold)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(Color.storBackground)
                        .background(Color.storAccent, in: Capsule())
                }
                Button { appState.selectedTab = .plan } label: {
                    Text("See the plan")
                        .storText(15, weight: .medium)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(Color.storAccent)
                }
            }
            .buttonStyle(.plain)
        }
        .padding(Spacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .storSolidCard(radius: Radius.xl, fill: .storAccentSoft)
        .clipped()
        .animation(.easeInOut(duration: 0.25), value: next.key)
        .sensoryFeedback(.success, trigger: done) { $1 > $0 }
    }
}

/// The two things the plan can't work without, shown until both are in.
struct GetStartedCard: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        LabelledCard(label: "Two steps to your first plan") {
            VStack(spacing: 0) {
                step("Add take-home pay", isDone: appState.plan.income > 0, route: .household)
                RowSeparator(isVisible: true)
                step("Add your bills", isDone: !appState.plan.bills.isEmpty, route: .bills)
            }
        }
    }

    private func step(_ title: String, isDone: Bool, route: Route) -> some View {
        NavigationLink(value: route) {
            HStack(spacing: Spacing.sm) {
                Image(systemName: isDone ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isDone ? Color.storPositive : Color.storTertiaryLabel)
                Text(title).storText(16).foregroundStyle(Color.storInk)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Color.storTertiaryLabel)
            }
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityValue(isDone ? "Done" : "To do")
    }
}

/// The three bills nearest to leaving the pot.
struct BillsPreviewCard: View {
    @Environment(AppState.self) private var appState
    @Environment(\.money) private var money

    private var upcoming: [Bill] {
        Array(appState.upcomingBills.prefix(3))
    }

    private var trailing: String {
        let total = upcoming.reduce(0) { $0 + $1.thisMonth }
        return "\(money(total)) by \(MonthCalendar.format(upcoming.last?.dueDate(in: appState.month) ?? appState.month.date, "d MMM"))"
    }

    var body: some View {
        if upcoming.isEmpty {
            NavigationLink(value: Route.bills) {
                LabelledCard(label: "Upcoming shared bills") {
                    EmptyCardNote(text: "Nothing else is due this month. Give a bill a due day and it shows here before it’s paid.")
                }
            }
            .buttonStyle(.plain)
        } else {
            billsCard
        }
    }

    private var billsCard: some View {
        NavigationLink(value: Route.bills) {
            VStack(alignment: .leading, spacing: 0) {
                CardHeader(
                    label: "Upcoming shared bills",
                    trailingText: trailing
                )
                .padding(.bottom, 13)

                AdaptiveStack(spacing: Spacing.sm) {
                    ForEach(upcoming) { bill in
                        billTile(bill)
                    }
                }
            }
            .padding(Spacing.lg)
            .frame(maxWidth: .infinity, alignment: .leading)
            .storCard()
        }
        .buttonStyle(.plain)
    }

    private func billTile(_ bill: Bill) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            MonoLabel(MonthCalendar.format(bill.dueDate(in: appState.month) ?? appState.month.date, "EEE d").uppercased(), size: 10, tracking: 0.06,
                      color: .storTertiaryLabel)

            Text(money(bill.thisMonth))
                .storText(13, weight: .medium)
                .tracking(-0.13)
                .foregroundStyle(Color.storInk)
                .padding(.top, 5)
                .padding(.bottom, 2)

            Text(bill.isEstimated ? "\(bill.name), est." : bill.name)
                .storText(11)
                .lineSpacing(1)
                .foregroundStyle(Color.storSecondaryLabel)
                .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 11)
        .background(Color.storBackground)
        .clipShape(.rect(cornerRadius: Radius.sm, style: .continuous))
    }
}

/// The three most recent movements across every ledger.
struct LatestCard: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CardHeader(label: "Recent activity", actionTitle: "Spending") {
                appState.selectedTab = .spending
            }
            .padding(.bottom, Spacing.xs)

            if appState.allTransactions.isEmpty {
                EmptyCardNote(text: "Nothing yet. Add your first spend and it will show here.")
            }
            ForEach(Array(appState.allTransactions.prefix(3).enumerated()), id: \.element.id) { index, tx in
                CompactTransactionRow(transaction: tx, isFirst: index == 0)
            }
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.top, Spacing.lg)
        .padding(.bottom, Spacing.sm)
        .frame(maxWidth: .infinity, alignment: .leading)
        .storCard()
    }
}
