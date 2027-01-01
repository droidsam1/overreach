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
    public let interruption: InterruptedWeekExplanation?

    init(block: TrainingBlock, weeks: [PlanWeek], calendar: Calendar, historyAvailable: Bool = true,
         checkIns: [CheckIn]? = nil,
         maintenance: StrengthMaintenanceIntent? = nil) {
        interruption = .make(
            block: block, weeks: weeks, historyAvailable: historyAvailable, checkIns: checkIns, maintenance: maintenance
        )
        id = block.start
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).day().month(.abbreviated).year()
        let date = block.start.startDate(in: calendar).formatted(style)
        title = "\(block.name ?? block.focus.displayName) \u{00B7} \(date)"
        let planned = weeks.reduce(0) { $0 + $1.planned }
        let credited = weeks.reduce(0) { $0 + min($1.done, $1.planned) }
        if historyAvailable, let lastWeek = weeks.last?.week {
            let extra = weeks.reduce(0) { $0 + max(0, $1.done - $1.planned) }
            summary = extra > 0
                ? L10n.format("Through block week {1}: {2} of {3} planned sessions credited · {4} extra sessions",
                              lastWeek, credited, planned, extra)
                : L10n.format(
                    "Through block week {1}: {2} of {3} planned sessions credited", lastWeek, credited, planned
                )
        } else {
            summary = L10n.text("Strength history unavailable")
        }
        fraction = historyAvailable && planned > 0 ? min(1, Double(credited) / Double(planned)) : nil
        self.weeks = weeks.reversed().map { week in
            let intervalStyle = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
                .day().month(.abbreviated).year()
            let interval = L10n.format(
                "Block week {1} · {2}–{3}", week.week,
                week.start.startDate(in: calendar).formatted(intervalStyle),
                week.end.startDate(in: calendar).formatted(intervalStyle)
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
        _ progress: [(block: TrainingBlock, weeks: [PlanWeek])], in calendar: Calendar,
        checkIns: [CheckIn]? = nil, maintenance: StrengthMaintenanceIntent? = nil
    ) -> [Self] {
        makeRows(progress, calendar: calendar, historyAvailable: true, checkIns: checkIns, maintenance: maintenance)
    }

    static func makeRows(
        _ progress: [(block: TrainingBlock, weeks: [PlanWeek])], calendar: Calendar, historyAvailable: Bool,
        checkIns: [CheckIn]? = nil, maintenance: StrengthMaintenanceIntent? = nil
    ) -> [Self] {
        progress.map {
            Self(block: $0.block, weeks: $0.weeks, calendar: calendar, historyAvailable: historyAvailable,
                 checkIns: checkIns, maintenance: maintenance)
        }
    }
}
