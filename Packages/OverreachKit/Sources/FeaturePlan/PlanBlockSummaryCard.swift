import DesignSystem
import PlanPresentation
import SwiftUI

/// Goal, target date, priorities, running goal and the calendar: everything that changes what the plan aims at.
struct PlanBlockSummaryCard: View {
    let summary: PlanBlockSummary

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.small) {
                Text("Current block").font(.subheadline).foregroundStyle(.primary)
                Text(verbatim: summary.title).font(.title2.weight(.heavy))
                    .fixedSize(horizontal: false, vertical: true)
                if let line = summary.blockLine {
                    Text(verbatim: line).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                }
                if let since = summary.since {
                    Text(verbatim: since)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if summary.hasBar {
                    ProgressBar(
                        segments: [
                            .init(fraction: summary.strengthSegment, color: ActivityPalette.strength),
                            .init(fraction: summary.runSegment, color: ActivityPalette.run),
                        ],
                        accessibilityLabel: summary.accessibilityLabel, accessibilityValue: ""
                    )
                    .accessibilityHidden(true)
                }
                if let line = summary.weekLine {
                    Text(verbatim: line)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: summary.accessibilityLabel))
    }
}
