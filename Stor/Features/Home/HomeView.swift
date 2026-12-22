import SwiftUI

/// What needs doing, what's left to spend, and one thing worth knowing.
struct HomeView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.money) private var money
    @State private var newPot: BillDraft?

    var body: some View {
        @Bindable var state = appState

        VStack(spacing: 0) {
            header

            ScrollView {
                VStack(spacing: Spacing.md) {
                    if !appState.hasPlan { GetStartedCard() }
                    if appState.hasPlan, let next = appState.nextTransfer { PaydayCard(next: next) }

                    SegmentedPill(options: appState.ledgers, selection: $state.ledger,
                                  label: { appState.name(for: $0) }, dot: { $0.accent })

                    HeroCard(model: appState.safeToSpend, accent: appState.ledger.accent, daysLeft: appState.month.daysLeft,
                             setUpTitle: appState.ledger == .joint ? "Add a spending pot" : nil) {
                        newPot = BillDraft(starter: "", group: "", kind: .pot)
                    }

                    if appState.ledger == .joint && !appState.pots.isEmpty {
                        PotsCard(actionTitle: "Spending") { appState.selectedTab = .spending }
                    }
                    if let lesson = appState.featuredLesson {
                        Button { appState.openLesson(lesson.topic) } label: {
                            TakeawayCard(label: "Worth knowing", title: lesson.title,
                                         text: "\(lesson.figure) \(lesson.figureNote). \(lesson.text)")
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens this in Learn")
                    }
                    if !appState.plan.bills.isEmpty { BillsPreviewCard() }
                    LatestCard()
                    statTiles
                }
                .screenInset()
                .padding(.top, Spacing.xxs)
                .padding(.bottom, Spacing.xl)
            }
            .scrollIndicators(.hidden)
            .refreshable { await appState.refresh() }
        }
        .background(Color.storBackground)
        .sheet(item: $newPot) { NewBillSheet(draft: $0) }
    }

    private var header: some View {
        HStack(spacing: Spacing.sm) {
            NavigationLink(value: Route.household) {
                Group {
                    if appState.members.allSatisfy(\.initials.isEmpty) {
                        Image(systemName: "person.2").font(.system(size: 14, weight: .medium))
                    } else {
                        Text(appState.members.map { String($0.initials.prefix(1)) }.joined())
                            .storMono(12, weight: .semibold)
                    }
                }
                .foregroundStyle(Color.storAccent)
                .frame(width: 44, height: 44)
                .background(Color.storAccentSoft, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Household settings")

            VStack(alignment: .leading, spacing: 1) {
                MonoLabel(appState.month.todayLabel)
                Text(appState.snapshot.name.isEmpty ? "Your household" : appState.snapshot.name)
                    .storDisplay(20)
                    .foregroundStyle(Color.storInk)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
            }

            Spacer(minLength: Spacing.sm)

            if !appState.snapshot.alerts.isEmpty {
                NavigationLink(value: Route.alerts) {
                    Image(systemName: "bell.badge")
                        .font(.system(size: 16))
                        .foregroundStyle(Color.storInk)
                        .frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Alerts")
            }
            AddSpendButton()
        }
        .screenInset()
        .padding(.top, Spacing.sm)
        .padding(.bottom, Spacing.md)
    }

    private var statTiles: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Spacing.sm + 2) { summaryTiles }
            VStack(spacing: Spacing.sm) { summaryTiles }
        }
    }

    @ViewBuilder private var summaryTiles: some View {
        if let recap = appState.snapshot.recaps.last {
            StatTile(label: "\(recap.month) recap", value: money.signed(recap.total - recap.budget), footnote: "vs budget") {
                appState.selectedRecapID = recap.id
                appState.homePath = [.recap]
            }
        }
        if let netWorth = appState.snapshot.netWorth {
            StatTile(label: "Net worth", value: money.thousands(netWorth.current),
                     footnote: "\(money.signed(netWorth.monthlyChange)) this month",
                     footnoteColor: netWorth.monthlyChange < 0 ? .storNegative : .storPositive) {
                appState.homePath = [.wealth]
            }
        }
    }
}

#if DEBUG
#Preview { NavigationStack { HomeView() }.environment(AppState.preview) }
#endif
