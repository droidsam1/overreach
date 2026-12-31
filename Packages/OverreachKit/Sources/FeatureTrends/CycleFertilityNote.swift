import DesignSystem
import SwiftUI
import TrendsPresentation

/// The fertile window with its warnings, read as one by VoiceOver so none is skipped.
struct CycleFertilityNote: View {
    let fertile: CycleFertility

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            Text(fertile.title).font(.headline).accessibilityAddTraits(.isHeader)
            ForEach(fertile.warnings, id: \.self) { Text($0).font(.subheadline) }
            Text(fertile.evidence).font(.footnote).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}
