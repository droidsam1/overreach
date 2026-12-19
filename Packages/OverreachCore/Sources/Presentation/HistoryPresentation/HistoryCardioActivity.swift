import Domain
import Foundation
import PresentationKit

public struct HistoryCardioActivity: Sendable {
    let source: DataSourceKind
    let filter: HistoryActivityFilter
    public let id: String
    public let title: String
    public let sport: String
    public let startedAt: Date
    public let duration: String
    public let metrics: [HistoryMetric]

    public var sourceText: String { source.displayName }

    init(_ activity: CardioActivity, format: Format) {
        id = activity.id
        source = activity.source
        filter = activity.kind == .swimming ? .swimming : .cycling
        sport = activity.kind == .indoorCycling ? L10n.text("Indoor cycling") : filter.title
        let name = activity.name?.trimmingCharacters(in: .whitespacesAndNewlines)
        title = name.flatMap { $0.isEmpty ? nil : $0 } ?? sport
        startedAt = activity.startedAt
        duration = Duration.seconds(activity.durationSeconds)
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))
        metrics = [
            activity.distanceMeters.map {
                HistoryMetric(
                    label: L10n.text("Distance"),
                    value: format.number($0 / 1_000, maxFractionDigits: 2) + " km"
                )
            },
            activity.averageHeartRate.map {
                HistoryMetric(
                    label: L10n.text("Average heart rate"),
                    value: format.number($0, maxFractionDigits: 0) + " bpm"
                )
            }
        ].compactMap { $0 }
    }
}
