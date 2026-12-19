import Domain
import Foundation

/// Shared display values for an imported cycling or swimming activity.
public struct CardioActivitySummary: Identifiable, Hashable, Sendable {
    public struct Identifier: Hashable, Sendable {
        public let source: DataSourceKind
        public let activityID: String
    }

    public let id: Identifier
    public let kind: CardioActivity.Kind
    public let title: String
    public let sport: String
    public let startedAt: Date
    public let duration: String
    public let distance: String?
    public let averageHeartRate: String?

    public var sourceText: String { id.source.displayName }

    public init(_ activity: CardioActivity, format: Format) {
        id = Identifier(source: activity.source, activityID: activity.id)
        kind = activity.kind
        sport = switch activity.kind {
        case .cycling: L10n.text("Cycling")
        case .indoorCycling: L10n.text("Indoor cycling")
        case .swimming: L10n.text("Swimming")
        }
        let name = activity.name?.trimmingCharacters(in: .whitespacesAndNewlines)
        title = name.flatMap { $0.isEmpty ? nil : $0 } ?? sport
        startedAt = activity.startedAt
        duration = Duration.seconds(activity.durationSeconds)
            .formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated))
        distance = activity.distanceMeters.map { format.number($0 / 1_000, maxFractionDigits: 2) + " km" }
        averageHeartRate = activity.averageHeartRate.map { format.number($0, maxFractionDigits: 0) + " bpm" }
    }
}
