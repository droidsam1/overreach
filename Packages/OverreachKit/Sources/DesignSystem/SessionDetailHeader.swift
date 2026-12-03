import SwiftUI

extension ActivityKind {
    /// The one symbol of the activity (`Symbols`).
    public var symbolName: String {
        switch self {
        case .strength: Symbols.strength
        case .run: Symbols.run
        case .walk: Symbols.walk
        case .rest: Symbols.rest
        }
    }
}

/// The summary card that opens every session detail (Today, History and Plan): the activity tile, title and date, up to
/// three totals and a record row when there is one. The details (sets, splits) follow it and the sources close the
/// screen. Display values only; VoiceOver reads the whole card as one sentence.
///
/// Inside a `List` the card is a clear, separator-free row so the list keeps its swipeable and editable rows below.
public struct SessionDetailHeader: View {
    private let activity: ActivityKind
    private let title: String
    private let subtitle: String
    private let metrics: [SummaryMetric]
    private let record: String?

    /// - Parameters:
    ///   - subtitle: when it happened or is planned, already formatted.
    ///   - metrics: up to three totals; none for a planned session.
    public init(
        activity: ActivityKind, title: String, subtitle: String, metrics: [SummaryMetric] = [], record: String? = nil
    ) {
        self.activity = activity
        self.title = title
        self.subtitle = subtitle
        self.metrics = metrics
        self.record = record
    }

    /// A recorded session: the subtitle is the date with weekday and time.
    public init(
        activity: ActivityKind, title: String, date: Date, metrics: [SummaryMetric] = [], record: String? = nil
    ) {
        self.init(
            activity: activity, title: title,
            subtitle: date.formatted(.dateTime.weekday().day().month().year().hour().minute()),
            metrics: metrics, record: record
        )
    }

    private var sentence: String {
        let totals = metrics.map { "\($0.label) \($0.value)" }
        return ([title, subtitle] + totals + [record].compactMap { $0 }).joined(separator: ", ")
    }

    public var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Spacing.medium) {
                AdaptiveStack(verticalAlignment: .center, spacing: Spacing.medium) {
                    IconTile(symbolName: activity.symbolName, color: activity.color)
                    VStack(alignment: .leading, spacing: Spacing.xSmall) {
                        Text(verbatim: title)
                            .font(.title3.weight(.heavy))
                            .fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: subtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                SummaryTiles(metrics)
                if let record { TrainingRecordRow(record, tone: .completed(activity)) }
            }
            .frame(minHeight: 44)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: sentence))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }
}

#Preview("Session detail header") {
    SessionDetailHeaderPreview().preferredColorScheme(.light)
}

#Preview("Session detail header, dark and accessibility") {
    SessionDetailHeaderPreview()
        .preferredColorScheme(.dark)
        .environment(\.dynamicTypeSize, .accessibility3)
}

private struct SessionDetailHeaderPreview: View {
    var body: some View {
        ScrollView {
            VStack(spacing: Spacing.medium) {
                SessionDetailHeader(
                    activity: .run, title: "Easy run", date: .now,
                    metrics: [
                        SummaryMetric(label: "Distance", value: "12.3 km"),
                        SummaryMetric(label: "Duration", value: "1:04:28"),
                        SummaryMetric(label: "Pace", value: "5:14 /km")
                    ],
                    record: "Longest run this block"
                )
                SessionDetailHeader(
                    activity: .strength, title: "Push A", date: .now,
                    metrics: [
                        SummaryMetric(label: "Sets", value: "18"),
                        SummaryMetric(label: "Volume", value: "9,400 kg")
                    ]
                )
                SessionDetailHeader(activity: .run, title: "Tempo run", subtitle: "Thursday")
            }
            .padding()
        }
    }
}
