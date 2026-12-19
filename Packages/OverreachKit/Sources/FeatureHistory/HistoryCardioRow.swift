import DesignSystem
import HistoryPresentation
import SwiftUI

struct HistoryCardioRow: View {
    let activity: HistoryCardioActivity

    var body: some View {
        NavigationLink {
            List {
                Text(activity.startedAt, format: .dateTime.day().month().year().hour().minute())
                LabeledContent("Duration", value: activity.duration)
                ForEach(activity.metrics) { metric in
                    LabeledContent(metric.label, value: metric.value)
                }
                LabeledContent("Sources", value: activity.sourceText)
            }
            .navigationTitle(activity.title)
        } label: {
            VStack(alignment: .leading, spacing: Spacing.xSmall) {
                Text(activity.title).font(.headline)
                if activity.title != activity.sport {
                    Text(activity.sport).font(.subheadline).foregroundStyle(.secondary)
                }
                Text(activity.startedAt, format: .dateTime.day().month().hour().minute())
                    .font(.subheadline).foregroundStyle(.secondary)
                Text("\(activity.duration) · \(activity.sourceText)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
