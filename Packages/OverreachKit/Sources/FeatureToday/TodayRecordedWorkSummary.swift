import DesignSystem
import SwiftUI
import TodayPresentation

struct TodayRecordedWorkSummary: View {
    let done: TodayDone?

    var body: some View {
        if let done {
            let tone = StatusTone.completed(done.activity?.kind)
            Card(tone: tone, radius: Radius.tile) {
                VStack(alignment: .leading, spacing: Spacing.small) {
                    Text(verbatim: done.title)
                        .font(.subheadline.weight(.semibold))
                        .accessibilityAddTraits(.isHeader)
                    TodayDoneSummary(done: done, tone: tone)
                }
            }
        }
    }
}
