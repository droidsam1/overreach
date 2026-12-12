import Analytics
import Domain
import Foundation
import PresentationKit

public struct RunLinkSuggestion: Identifiable, Sendable {
    let candidate: NearbyRunMatching.Candidate
    public let activity: String
    public let session: String

    public var id: String {
        "\(candidate.entry.id)/\(candidate.activity.source)/\(candidate.activity.id)"
    }

    init(_ candidate: NearbyRunMatching.Candidate, calendar: Calendar) {
        self.candidate = candidate
        let date = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday().day().month(.abbreviated)
        let time = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).hour().minute()
        let run = candidate.activity
        let name = run.name ?? L10n.text("Run")
        activity = [name, run.startedAt.formatted(date), run.startedAt.formatted(time)].joined(separator: " · ")
        let plannedDate = candidate.entry.day.startDate(in: calendar).formatted(date)
        session = [candidate.entry.calendarTitle(), plannedDate].joined(separator: " · ")
    }
}
