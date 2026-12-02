import DesignSystem
import SwiftUI
import TodayPresentation

/// Today's card for a localized pain or soreness report. Renders `PainGuidanceCard`; the readiness light is unaffected.
struct PainGuidanceView: View {
    let card: PainGuidanceCard

    private var tone: StatusTone {
        switch card.emphasis {
        case .urgent: .critical
        case .caution: .caution
        case .calm: .neutral
        }
    }

    var body: some View {
        Card(tone: tone, radius: Radius.tile) {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text(card.title).font(.headline).accessibilityAddTraits(.isHeader)
                Text(card.body).font(.subheadline)
                Text(card.footnote).font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}
