import SwiftUI

/// What the selected ledger can still spend. Takes the ledger's accent as its ground, so
/// switching ledger recolours the top of the screen.
struct HeroCard: View {
    let model: SafeToSpend
    let accent: Color
    let daysLeft: Int
    /// Offered instead of the calculation while there is nothing to calculate.
    var setUpTitle: String?
    var onSetUp: () -> Void = {}
    @Environment(\.money) private var money
    @State private var showsCalculation = false

    var body: some View {
        if model.isEmpty { empty } else {
            Button { showsCalculation = true } label: { summary }
                .buttonStyle(.plain)
                .accessibilityHint("Shows how this amount is worked out")
                .sheet(isPresented: $showsCalculation) { calculation }
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 14) {
            MonoLabel(model.label, color: .storBackground.opacity(0.75))
            Text(model.caption)
                .storDisplay(22)
                .lineSpacing(2)
                .foregroundStyle(Color.storBackground)
            if let setUpTitle {
                Button(action: onSetUp) {
                    Label(setUpTitle, systemImage: "plus")
                        .storText(14, weight: .semibold)
                        .foregroundStyle(accent)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Color.storBackground, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .storSolidCard(radius: Radius.xxl, fill: accent)
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 0) {
            AdaptiveStack(spacing: Spacing.sm) {
                MonoLabel(model.remaining < 0 ? "Over by" : model.label, color: .storBackground.opacity(0.75))
                Spacer(minLength: Spacing.sm)
                MonoLabel(daysLeft == 1 ? "Last day" : "\(daysLeft) days left", tracking: 0.06, color: .storBackground.opacity(0.75))
            }

            Text(money(abs(model.remaining)))
                .storDisplay(58)
                .tracking(-1.16)
                .contentTransition(.numericText())
                .foregroundStyle(Color.storBackground)
                .padding(.top, 14)
                .minimumScaleFactor(0.6)
                .lineLimit(1)

            Text(model.caption)
                .storText(14)
                .foregroundStyle(Color.storBackground.opacity(0.8))

            GeometryReader { geometry in
                let total = max(model.planned, model.spent + model.bills, 1)
                HStack(spacing: 2) {
                    Rectangle().fill(Color.storBackground.opacity(0.45))
                        .frame(width: geometry.size.width * (model.spent + model.bills) / total)
                    Rectangle().fill(Color.storLime)
                }
                .clipShape(Capsule())
            }
            .frame(height: 8)
            .padding(.top, Spacing.xl)
            .accessibilityHidden(true)

            AdaptiveStack(spacing: Spacing.sm) {
                Text(pace).storText(14, weight: .medium)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: Spacing.sm)
                Image(systemName: "info.circle").accessibilityHidden(true)
            }
            .foregroundStyle(Color.storBackground)
            .padding(.top, Spacing.md)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .storSolidCard(radius: Radius.xxl, fill: accent)
    }

    private var pace: String {
        guard let daily = model.perDay(daysLeft: daysLeft) else {
            return model.remaining < 0 ? "More has gone out than the plan set aside" : "All of it is spent for this month"
        }
        return daysLeft == 1 ? "\(money(daily)) for today" : "That’s \(money(daily)) a day until the month ends"
    }

    private var calculation: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("Set aside by your plan", value: money(model.planned))
                    if model.bills > 0 { LabeledContent("Personal bills", value: money(-model.bills)) }
                    LabeledContent("Spent so far", value: money(-model.spent))
                }
                Section {
                    LabeledContent(model.remaining < 0 ? "Over by" : "Left to spend", value: money(abs(model.remaining)))
                        .font(.headline)
                } footer: {
                    Text("This comes from your payday plan, so it already leaves out the household’s bills, savings and investing. Every spend you add takes it down.")
                }
            }
            .navigationTitle("How it’s worked out")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { showsCalculation = false } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
