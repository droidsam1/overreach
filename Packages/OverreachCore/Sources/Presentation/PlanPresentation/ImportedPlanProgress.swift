import Analytics
import Domain
import Foundation
import PresentationKit

/// Session counts in Recovery & Progress, grouped by the plan's block and week.
public struct ImportedPlanProgressRow: Identifiable, Hashable, Sendable {
    public struct Week: Identifiable, Hashable, Sendable {
        public let id: Int
        public let title: String
        public let summary: String
    }

    public let id: CalendarDay
    public let title: String
    public let summary: String
    public let weeks: [Week]
    public let fraction: Double?

    init(block: TrainingBlock, weeks: [PlanWeek], calendar: Calendar, historyAvailable: Bool = true) {
        id = block.start
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).day().month(.abbreviated).year()
        let date = block.start.startDate(in: calendar).formatted(style)
        title = "\(block.name ?? block.focus.displayName) \u{00B7} \(date)"
        let done = weeks.reduce(0) { $0 + $1.done }
        let planned = weeks.reduce(0) { $0 + $1.planned }
        if historyAvailable, let lastWeek = weeks.last?.week {
            let extra = weeks.reduce(0) { $0 + max(0, $1.done - $1.planned) }
            let elapsed = L10n.format("Through block week {1}: {2} completed / {3} planned", lastWeek, done, planned)
            summary = extra > 0 ? elapsed + " · " + L10n.format("Extra sessions: {1}", extra) : elapsed
        } else {
            summary = L10n.text("Strength history unavailable")
        }
        let adherentDone = weeks.reduce(0) { $0 + min($1.done, $1.planned) }
        fraction = historyAvailable && planned > 0 ? min(1, Double(adherentDone) / Double(planned)) : nil
        self.weeks = weeks.reversed().map { week in
            let firstDay = block.start.adding(days: (week.week - 1) * 7, calendar: calendar)
            let lastDay = firstDay.adding(days: 6, calendar: calendar)
            let intervalStyle = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
                .day().month(.abbreviated).year()
            let interval = L10n.format(
                "Block week {1} · {2}–{3}", week.week,
                firstDay.startDate(in: calendar).formatted(intervalStyle),
                lastDay.startDate(in: calendar).formatted(intervalStyle)
            )
            return Week(
                id: week.week,
                title: interval,
                summary: historyAvailable ? Self.sessionCount(done: week.done, planned: week.planned)
                    : L10n.text("Strength history unavailable")
            )
        }
    }

    private static func sessionCount(done: Int, planned: Int) -> String {
        L10n.format("{1} completed / {2} planned", done, planned)
    }

    static func makeRows(
        blocks: [TrainingBlock], sessions: [StrengthSession], now: Date, calendar: Calendar,
        historyAvailable: Bool
    ) -> [Self] {
        makeRows(
            PlanReviewer.blockProgress(blocks: blocks, sessions: sessions, now: now, calendar: calendar),
            calendar: calendar, historyAvailable: historyAvailable
        )
    }

    static func unavailableRows(_ profile: AthleteProfile, at now: Date, in calendar: Calendar) -> [Self] {
        makeRows(blocks: profile.declaredBlocks, sessions: [], now: now, calendar: calendar, historyAvailable: false)
    }

    static func availableRows(
        _ progress: [(block: TrainingBlock, weeks: [PlanWeek])], in calendar: Calendar
    ) -> [Self] {
        makeRows(progress, calendar: calendar, historyAvailable: true)
    }

    static func makeRows(
        _ progress: [(block: TrainingBlock, weeks: [PlanWeek])], calendar: Calendar, historyAvailable: Bool
    ) -> [Self] {
        progress.map {
            Self(block: $0.block, weeks: $0.weeks, calendar: calendar, historyAvailable: historyAvailable)
        }
    }
}
