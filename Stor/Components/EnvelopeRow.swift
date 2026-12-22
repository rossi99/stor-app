import SwiftUI

/// A spending pot: its name, what's left, and how much of it has gone.
struct EnvelopeRow: View {
    let envelope: Envelope
    @Environment(\.money) private var money

    private var tint: Color { envelope.isOver ? .storNegative : .storAccent }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            AdaptiveStack(spacing: Spacing.sm) {
                Text(envelope.name).storText(15, weight: .medium).foregroundStyle(Color.storInk)
                Spacer(minLength: Spacing.sm)
                MonoText(envelope.rightLabel(money), size: 13, color: tint)
            }
            ProgressTrack(fraction: envelope.fraction, height: TrackHeight.hero, fill: tint)
            MonoText("\(money(envelope.spent)) of \(money(envelope.budget))", color: .storTertiaryLabel)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Every joint spending pot, plus anything spent outside them.
struct PotsCard: View {
    var actionTitle: String?
    var action: (() -> Void)?
    @Environment(AppState.self) private var appState
    @Environment(\.money) private var money

    var body: some View {
        LabelledCard(label: "Spending pots", actionTitle: actionTitle, action: action) {
            VStack(spacing: Spacing.lg) {
                ForEach(appState.pots) { EnvelopeRow(envelope: $0) }
                if appState.unplannedSpending > 0 {
                    AdaptiveStack(spacing: Spacing.sm) {
                        Text("Not from a pot").storText(15, weight: .medium).foregroundStyle(Color.storInk)
                        Spacer(minLength: Spacing.sm)
                        MonoText("\(money(appState.unplannedSpending)) spent", size: 13, color: .storSecondaryLabel)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
