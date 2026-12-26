import DesignSystem
import PlanPresentation
import SwiftUI

struct PlanWeekProgressLine: View {
    let line: PlanProgress.Line

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xSmall) {
            if let fraction = line.fraction {
                ProgressBar(
                    segments: [.init(fraction: fraction, color: StatusTone.done.accent)],
                    accessibilityLabel: line.accessibilityLabel, accessibilityValue: ""
                )
                .accessibilityHidden(true)
            }
            Text(line.title).font(.subheadline).accessibilityLabel(Text(line.accessibilityLabel))
        }
    }
}
