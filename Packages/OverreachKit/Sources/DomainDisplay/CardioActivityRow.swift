import DesignSystem
import PresentationKit
import SwiftUI

/// The row and detail shared by the activity list, calendar and Today.
public struct CardioActivityRow: View {
    private let activity: CardioActivitySummary
    private let showsDate: Bool
    private let showsDisclosureIndicator: Bool

    public init(
        activity: CardioActivitySummary, showsDate: Bool = true, showsDisclosureIndicator: Bool = false
    ) {
        self.activity = activity
        self.showsDate = showsDate
        self.showsDisclosureIndicator = showsDisclosureIndicator
    }

    public var body: some View {
        NavigationLink {
            List {
                Text(activity.startedAt, format: .dateTime.day().month().year().hour().minute())
                LabeledContent("Duration", value: activity.duration)
                if let distance = activity.distance {
                    LabeledContent("Distance", value: distance)
                }
                if let heartRate = activity.averageHeartRate {
                    LabeledContent("Average heart rate", value: heartRate)
                }
                LabeledContent("Sources", value: activity.sourceText)
            }
            .navigationTitle(activity.title)
        } label: {
            HStack(spacing: Spacing.small) {
                IconTile(symbolName: activity.kind == .swimming ? Symbols.swimming : Symbols.cycling, color: .secondary)
                VStack(alignment: .leading, spacing: Spacing.xSmall) {
                    Text(activity.title).font(.headline)
                    if activity.title != activity.sport {
                        Text(activity.sport).font(.subheadline).foregroundStyle(.secondary)
                    }
                    if showsDate {
                        Text(activity.startedAt, format: .dateTime.day().month().hour().minute())
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    Text("\(activity.duration) · \(activity.sourceText)")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if showsDisclosureIndicator {
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .accessibilityElement(children: .combine)
        }
    }
}
