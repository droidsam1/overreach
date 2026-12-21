import Domain
import Foundation

/// Shared presentation facts for one day of recorded training. Marker sports are unique and ordered;
/// activity summaries retain one row per imported cardio activity, including repeated rides.
public struct RecordedDayPresentation: Hashable, Sendable {
    public let sports: [RecordedSport]
    public let cardioActivities: [CardioActivitySummary]
    public let accessibilityLabel: String

    public init(sports: [RecordedSport], cardioActivities: [CardioActivitySummary] = []) {
        let orderedSports = RecordedSport.orderedUnique(sports + cardioActivities.map { $0.kind.recordedSport })
        self.sports = orderedSports
        self.cardioActivities = cardioActivities
        self.accessibilityLabel = orderedSports.isEmpty
            ? L10n.text("Nothing recorded on this day.")
            : L10n.format("Recorded: {1}", orderedSports.map(\.accessibilityName).formatted(.list(type: .and)))
    }
}
