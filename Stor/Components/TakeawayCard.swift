import SwiftUI

/// The lime "one thing" card — the single observation worth acting on.
struct TakeawayCard: View {
    let label: String
    var title: String?
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            MonoLabel(label, size: 10, color: .storLimeLabel)
            if let title {
                Text(title).storDisplay(20).multilineTextAlignment(.leading).foregroundStyle(Color.storLimeInk)
            }
            Text(text)
                .multilineTextAlignment(.leading)
                .storText(15.5)
                .tracking(-0.124)
                .lineSpacing(3)
                .foregroundStyle(Color.storLimeInk)
        }
        .padding(Spacing.lg + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .storSolidCard(radius: Radius.xl, fill: .storLime)
    }
}
