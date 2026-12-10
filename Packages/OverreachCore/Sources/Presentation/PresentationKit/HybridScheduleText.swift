import Analytics
import Domain
import Foundation

public struct PendingBlockStrengthRow: Sendable {
    public let title: String
    public let week: ClosedRange<CalendarDay>
    public let dateRange: String

    public init(_ pending: PendingBlockStrength, calendar: Calendar, locale: Locale = .current) {
        title = pending.routine.name
        week = pending.week
        let formatter = DateIntervalFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateTemplate = "MMMd"
        dateRange = formatter.string(from: week.lowerBound.startDate(in: calendar),
                                     to: week.upperBound.startDate(in: calendar))
    }
}

extension PlannedStrength {
    public func displayName(routineName: String?) -> String {
        guard routineID != nil else { return L10n.text("Strength rest day") }
        return routineName.map { L10n.format("Strength · {1}", $0) } ?? L10n.text("Scheduled routine unavailable")
    }
}

extension PlannedRun {
    public func calendarTitle(format: Format = Format()) -> String {
        purpose == .rest ? L10n.text("Running rest day") : displayName(format: format)
    }
}
