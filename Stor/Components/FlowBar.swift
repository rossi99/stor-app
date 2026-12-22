import SwiftUI

/// A month's pay as one bar, split into the places it goes, with the amounts beneath.
struct FlowBar: View {
    let rows: [BudgetPlan.Row]
    @Environment(\.money) private var money

    private static func colour(_ name: String) -> Color {
        switch name {
        case "Bills": .storAccent
        case "Spending pots": .storThird
        case "Savings": .storSam
        case "Investing": .storFourth
        default: .storAna
        }
    }

    var body: some View {
        let total = max(rows.reduce(0) { $0 + $1.amount }, 1)
        VStack(alignment: .leading, spacing: Spacing.lg) {
            GeometryReader { geometry in
                let width = geometry.size.width - CGFloat(max(0, rows.count - 1)) * 2
                HStack(spacing: 2) {
                    ForEach(rows) { row in
                        Rectangle().fill(Self.colour(row.name)).frame(width: max(0, width * row.amount / total))
                    }
                }
                .clipShape(.rect(cornerRadius: Radius.xs, style: .continuous))
            }
            .frame(height: 28)
            .accessibilityHidden(true)

            VStack(spacing: Spacing.sm + 2) {
                ForEach(rows) { row in
                    HStack(spacing: Spacing.sm) {
                        Circle().fill(Self.colour(row.name)).frame(width: 9, height: 9)
                        Text(row.name).storText(15).foregroundStyle(Color.storInk)
                        Spacer(minLength: Spacing.sm)
                        MonoText((row.amount / total).percentInt, color: .storTertiaryLabel)
                        MonoText(money(row.amount), size: 14)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
