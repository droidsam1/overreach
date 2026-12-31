import DesignSystem
import SwiftUI
import TrendsPresentation

/// Collapsed by default; each series is read as one VoiceOver element in the order of its lines.
struct RecoveryObservationsView: View {
    let card: RecoveryObservationsCard

    var body: some View {
        Card {
            DisclosureGroup {
                VStack(alignment: .leading, spacing: Spacing.medium) {
                    Text(card.period).font(.footnote)
                    ForEach(card.entries) { entry in
                        VStack(alignment: .leading, spacing: Spacing.xSmall) {
                            Text(entry.title).font(.subheadline.weight(.semibold))
                                .accessibilityAddTraits(.isHeader)
                            ForEach(entry.lines, id: \.self) { Text($0).font(.footnote) }
                        }
                        .accessibilityElement(children: .combine)
                    }
                    Text(card.limitation).font(.footnote).foregroundStyle(.secondary)
                    Text(card.evidence).font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, Spacing.small)
            } label: {
                Text(card.title).font(.headline)
            }
        }
    }
}
