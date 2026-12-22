import SwiftUI

/// The joint pots, then every movement grouped by day, filterable to one ledger.
struct SpendingView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.money) private var money

    @State private var deleting: Transaction?

    private var showsPots: Bool {
        (appState.feedFilter == nil || appState.feedFilter == .joint) && !appState.pots.isEmpty
    }

    /// `nil` is the "All" chip.
    private var filters: [Ledger?] {
        [nil, .joint] + appState.ledgers.filter { $0 != .joint }
    }

    var body: some View {
        @Bindable var state = appState

        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    ScreenTitle("Spending")
                    Spacer()
                    AddSpendButton(ledger: appState.feedFilter)
                }
                .screenInset()

                ChipRow(options: filters, selection: $state.feedFilter) { filter in
                    filter.map { appState.name(for: $0) } ?? "All"
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, Spacing.md)
            .padding(.bottom, Spacing.md)

            if appState.filteredTransactions.isEmpty && !showsPots {
                ContentUnavailableView {
                    Label("No transactions yet", systemImage: "list.bullet.rectangle")
                } description: {
                    Text(appState.feedFilter.map { "Spending paid from \(appState.name(for: $0)) will appear here." }
                         ?? "Your spending will appear here once you add an expense.")
                } actions: {
                    AddSpendButton(ledger: appState.feedFilter)
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: Spacing.lg + 2) {
                        if showsPots { PotsCard() }
                        ForEach(appState.transactionGroups, id: \.label) { group in
                            section(label: group.label, rows: group.rows)
                        }
                    }
                    .screenInset()
                    .padding(.top, Spacing.xxs)
                    .padding(.bottom, Spacing.xl)
                }
                .scrollIndicators(.hidden)
                .refreshable { await appState.refresh() }
            }
        }
        .background(Color.storBackground)
        .confirmationDialog("Delete this spend?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { spend in
            Button("Delete \(money(abs(spend.amount), decimals: 2))", role: .destructive) { appState.deleteSpend(spend) }
            Button("Cancel", role: .cancel) { }
        } message: { spend in
            Text(spend.title)
        }
        .animation(.easeInOut(duration: 0.2), value: appState.feedFilter)
    }

    private func section(label: String, rows: [Transaction]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                MonoLabel(label)
                Spacer(minLength: Spacing.sm)
                MonoText(money(outgoings(rows), decimals: 2), size: 10.5,
                         color: .storQuaternaryLabel)
            }
            .padding(.horizontal, 2)
            .padding(.bottom, Spacing.sm)

            RowCard {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, tx in
                    TransactionRow(transaction: tx, isFirst: index == 0)
                        .contextMenu {
                            if appState.canDelete(tx) {
                                Button("Delete", systemImage: "trash", role: .destructive) { deleting = tx }
                            }
                        }
                        .accessibilityActions {
                            if appState.canDelete(tx) { Button("Delete") { deleting = tx } }
                        }
                }
            }
        }
    }

    /// Money out only — income doesn't net off the day's spend.
    private func outgoings(_ rows: [Transaction]) -> Double {
        abs(rows.filter { $0.amount < 0 }.reduce(0) { $0 + $1.amount })
    }
}

#if DEBUG
#Preview {
    SpendingView().environment(AppState.preview)
}
#endif
