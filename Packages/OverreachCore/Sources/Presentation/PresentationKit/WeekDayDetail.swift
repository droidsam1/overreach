import Domain
import Foundation

/// Spoken and visible details for one calendar day.
public struct WeekDayDetail: Identifiable, Hashable, Sendable {
    public struct Activity: Hashable, Sendable {
        public let title: String
        public let state: String

        public init(title: String, state: State) {
            self.title = title
            self.state = state.title
        }
    }

    public enum State: Sendable {
        case planned, optional, done, missed

        var title: String {
            switch self {
            case .planned: L10n.text("Planned")
            case .optional: L10n.text("Optional")
            case .done: L10n.text("Completed")
            case .missed: L10n.text("Missed")
            }
        }
    }

    public let id: CalendarDay
    public let title: String
    public let activities: [Activity]

    public init(day: CalendarDay, activities: [Activity], calendar: Calendar) {
        id = day
        title = day.startDate(in: calendar).formatted(
            Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).weekday(.wide).day().month(.wide)
        )
        self.activities = activities
    }
}
