import DesignSystem
import PresentationKit
import SwiftUI
import WorkoutPresentation

/// The engine's target and status for one exercise, with reasons and their evidence level.
struct TargetSummaryView: View {
    let summary: TargetSummary
    let exerciseID: UUID

    var body: some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: Spacing.small) {
                if !summary.isStalled, let explanation = summary.statusExplanation {
                    Text(explanation)
                }
                ForEach(Array(summary.reasons.enumerated()), id: \.offset) { Text($0.element) }
                if !summary.stallSuggestions.isEmpty {
                    Text("Stalled — try, in order:").bold()
                    ForEach(Array(summary.stallSuggestions.enumerated()), id: \.offset) { Text($0.element) }
                }
                if !summary.reasons.isEmpty {
                    Text(verbatim: HealthAdviceText.disclaimer).font(.footnote).foregroundStyle(.secondary)
                }
                ReadingLinks(items: summary.readings.map(ReadingLinkItem.init))
            }
            .font(.subheadline)
            .foregroundStyle(.primary)
        } label: {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                AdaptiveStack {
                    Text(summary.targetLine).font(.subheadline.monospacedDigit())
                    if let status = summary.status {
                        if summary.isStalled {
                            StatusLabel(title: status, tone: .caution)
                                .font(.caption.weight(.semibold))
                        } else {
                            Text(status)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                        }
                    }
                }
                Label(summary.lastTimeLine, systemImage: "clock.arrow.circlepath")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier(["workout.target.last.time", exerciseID.uuidString].joined(separator: "."))
                Text(summary.focusLine)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                // A stall is shown with its reason without opening the details.
                if summary.isStalled, let explanation = summary.statusExplanation {
                    Text(explanation)
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
