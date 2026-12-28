import Domain
import Foundation
import PresentationKit

/// One cell of the month grid: a day of the shown month, or a blank before the 1st or after the last day.
public struct CalendarDayCell: Identifiable, Hashable, Sendable {
    public let id: String
    /// `nil` for a blank cell.
    public let day: CalendarDay?
    /// "19"; empty for a blank cell.
    public let number: String
    public let strengthSessions: Int
    public let runs: Int
    public let recordedSports: [RecordedSport]
    /// Steps against the average day of the shown month, from 0 to 1. `nil` without step data: no ring.
    public let stepsFraction: Double?
    public let isToday: Bool
    public let isFuture: Bool
    public let isSelected: Bool
    /// The day was marked as a deliberate rest on Today. A subtle mark, not an activity.
    public let isRest: Bool
    /// "Thursday 19 November. Strength: 1. Runs: 1. Steps: 8,412".
    public let accessibilityLabel: String

    public var isBlank: Bool { day == nil }
    public var hasStrength: Bool { strengthSessions > 0 }
    public var hasRun: Bool { runs > 0 }
    public var cardioSports: [RecordedSport] { recordedSports.filter { $0 == .cycling || $0 == .swimming } }
    public var hasCardio: Bool { !cardioSports.isEmpty }
}

/// A weekday heading of the grid ("M", "T", …), Monday first.
public struct CalendarWeekday: Identifiable, Hashable, Sendable {
    public let id: Int
    public let symbol: String
    public let name: String
}

/// One of the month totals under the grid: "12" + "Sessions".
public struct CalendarTotal: Identifiable, Hashable, Sendable {
    public let id: String
    public let value: String
    public let label: String
}

/// What happened on the selected day.
public struct CalendarDayDetail: Hashable, Sendable {
    public let day: CalendarDay
    /// "Thursday, 19 November"
    public let title: String
    public let sessions: [SessionSummary]
    public let recordings: [HistoryStrengthActivity]
    public let runs: [HistoryRunActivity]
    public let cardio: [CardioActivitySummary]
    /// "8,412 steps"; `nil` without step data.
    public let steps: String?
    public let isRest: Bool

    public var isEmpty: Bool {
        sessions.isEmpty && recordings.isEmpty && runs.isEmpty && cardio.isEmpty && steps == nil
    }
    public var emptyText: String {
        isRest ? L10n.text("Rest day. Recovery is training too.") : L10n.text("Nothing recorded on this day.")
    }
}
