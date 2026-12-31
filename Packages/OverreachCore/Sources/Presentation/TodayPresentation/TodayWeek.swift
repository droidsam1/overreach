import Domain
import Foundation
import PresentationKit
import TrainingServices

/// Display values of the "Your week" card on Today (ADR-0042, `docs/design/today-visual.md`): seven days, the
/// progress and its segments, one summary line and today's session. The counts come from `WeekProgress`, the answer
/// Plan shares.
public struct TodayCompletedSession: Identifiable, Hashable, Sendable {
    public enum Reference: Hashable, Sendable {
        case strength(UUID)
        case run(RunActivity)
    }

    public let id: String
    public let title: String
    public let date: String
    public let reference: Reference
    public let day: CalendarDay
    public let routineID: UUID?
    public let recordedSports: [RecordedSport]
}

public struct TodayWeek: Hashable, Sendable {
    public struct DayCell: Identifiable, Hashable, Sendable {
        public let id: CalendarDay
        /// Narrow weekday: "M", "T", "W"…
        public let label: String
        public let state: WeekDayState
        public let runBadge: WeekRunBadge?
        public let recordedSports: [RecordedSport]
        public let isToday: Bool
        /// A small dot: a rest day of the strength rotation that suits an easy run. Nothing is planned for it.
        public let hasRunWindow: Bool
        public let accessibilityLabel: String
        public let detail: WeekDayDetail
    }

    public enum SessionKind: Hashable, Sendable { case strength, run }
    public enum SessionTag: Hashable, Sendable { case today, adjusted }

    public struct Session: Hashable, Sendable {
        public let kind: SessionKind
        public let title: String
        /// "6 exercises · Bench press 80 kg × 5".
        public let detail: String?
        public let tag: SessionTag
        /// The planned run, struck through, when the advice changed it.
        public let originalTitle: String?
        public let occurrence: TodayPlannedOccurrence?
    }

    public let days: [DayCell]
    /// "Strength block · week 2 of 4"; `nil` without a declared block.
    public let blockTitle: String?
    /// 0…1, done against planned.
    public let fraction: Double
    /// Strength and run shares of the bar, each 0…1 of the planned sessions; together at most `fraction`.
    public let strengthSegment: Double
    public let runSegment: Double
    /// "4 of 6 sessions · today completes this week's strength".
    public let summary: String
    /// Today's session; `nil` when today is done, rest, or has nothing planned.
    public let session: Session?
    public let completedSessions: [TodayCompletedSession]
    public let plannedOccurrences: [TodayPlannedOccurrence]
    public var otherPlannedOccurrences: [TodayPlannedOccurrence] {
        plannedOccurrences.filter { occurrence in
            occurrence.status == nil && occurrence.id != session?.occurrence?.id
        }
    }
}

extension TodayWeek {
    /// The facts of today the card adds to the week.
    struct Today {
        var strength: ScheduledTrainingRow?
        var strengthDetail: String?
        var strengthMinutes: Int?
        var runs: [ScheduledTrainingRow] = []
        var adjustedRun: RunningOption.Adjustment?
        var runWindowDays: Set<CalendarDay> = []
    }

    static func make(
        _ progress: WeekProgress?, today: Today, completedSessions: [TodayCompletedSession] = [],
        plannedOccurrences: [TodayPlannedOccurrence] = [], recordedDays: [RecordedDay] = [],
        cardio: [CardioActivitySummary] = [],
        calendar: Calendar, format: Format, strengthAvailable: Bool = true
    ) -> Self? {
        guard let progress else { return nil }
        let recordedByDay = Dictionary(uniqueKeysWithValues: recordedDays.map { ($0.day, $0) })
        let recordedDayKeys = Set(recordedByDay.keys)
        let style = Date.FormatStyle(locale: format.locale, calendar: calendar, timeZone: calendar.timeZone)
        let days = progress.days.map { day in
            let label = day.day.startDate(in: calendar).formatted(style.weekday(.narrow))
            let full = day.day.startDate(in: calendar).formatted(style.weekday(.wide))
            // A window is for days with nothing planned or done; it never hides what the plan says.
            let sports = recordedByDay[day.day]?.recordedSports ?? []
            let state = day.displayState(recorded: sports)
            let badge = day.displayRunBadge(recorded: sports)
            let window = today.runWindowDays.contains(day.day) && day.done == .nothing && !day.isPlanned
                && sports.isEmpty
            let windowNote = window ? ". " + L10n.text("Possible run window") : ""
            var detail = dayDetail(day, occurrences: plannedOccurrences, completed: completedSessions,
                                   cardio: cardio, calendar: calendar)
            if sports.contains(.strength), !completedSessions.contains(where: {
                guard $0.day == day.day else { return false }
                if case .strength = $0.reference { return true }
                return false
            }) {
                detail = WeekDayDetail(
                    day: day.day, activities: detail.activities + [.init(title: RecordedSport.strength.displayName,
                                                                          state: .done)], calendar: calendar
                )
            }
            return DayCell(
                id: day.day, label: label, state: state, runBadge: badge, recordedSports: sports,
                isToday: day.isToday, hasRunWindow: window,
                accessibilityLabel: state.accessibilityLabel(
                    weekday: full, isToday: day.isToday, recorded: sports, runBadge: badge
                ) + windowNote,
                detail: detail
            )
        }
        let planned = progress.runsPlanned + (strengthAvailable ? progress.strengthPlanned : 0)
        let done = progress.runsDone + (strengthAvailable ? progress.strengthDone : 0)
        let fraction = planned > 0 ? min(1, Double(done) / Double(planned)) : 0
        let split = progress.strengthPlanned + progress.runsPlanned
        let (strengthSegment, runSegment): (Double, Double) = if split > 0, planned > 0 {
            (strengthAvailable ? min(1, Double(progress.strengthDone) / Double(planned)) : 0,
             min(1, Double(progress.runsDone) / Double(planned)))
        } else {
            (fraction, 0)
        }
        return Self(
            days: days,
            blockTitle: progress.block.map { block in
                let style = Date.FormatStyle(locale: format.locale, calendar: calendar, timeZone: calendar.timeZone)
                    .day().month(.abbreviated).year()
                let range = L10n.format("{1}–{2}", block.start.startDate(in: calendar).formatted(style),
                                        block.end.startDate(in: calendar).formatted(style))
                let title = block.name ?? L10n.format("{1} block", block.focus.displayName)
                return L10n.format("{1} · week {2} of {3} · {4}", title, block.week, block.weeks, range)
            },
            fraction: fraction, strengthSegment: strengthSegment, runSegment: runSegment,
            summary: summary(progress, recordedDays: recordedDayKeys, strengthAvailable: strengthAvailable),
            session: session(today, progress: progress, format: format),
            completedSessions: completedSessions, plannedOccurrences: plannedOccurrences
        )
    }

    static func recordedCardio(
        _ activities: [CardioActivity], now: Date, calendar: Calendar, format: Format
    ) -> [CardioActivitySummary] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return [] }
        return activities.filter { $0.startedAt >= week.start && $0.startedAt <= now }
            .sorted { $0.startedAt > $1.startedAt }
            .map { CardioActivitySummary($0, format: format) }
    }

    private static func summary(
        _ progress: WeekProgress, recordedDays: Set<CalendarDay>, strengthAvailable: Bool
    ) -> String {
        if !strengthAvailable {
            return progress.runsPlanned > 0
                ? L10n.format("Strength history unavailable · {1} of {2} runs", progress.runsDone, progress.runsPlanned)
                : L10n.text("Strength history unavailable")
        }
        guard progress.sessionsPlanned > 0 else {
            let done = progress.days.count {
                recordedDays.contains($0.day)
            }
            return done > 0 ? L10n.format("Days trained this week: {1}", done) : L10n.text("Nothing planned this week")
        }
        let count = L10n.format("{1} of {2} sessions", progress.sessionsDone, progress.sessionsPlanned)
        guard let today = progress.days.first(where: \.isToday) else { return count }
        let strengthPending = today.plannedStrength && ![.strength, .both].contains(today.done)
        let runPending = today.plannedRun && ![.run, .both].contains(today.done)
        let pending = (strengthPending ? 1 : 0) + (runPending ? 1 : 0)
        guard pending > 0, pending == progress.sessionsPlanned - progress.sessionsDone else { return count }
        return switch (strengthPending, runPending) {
        case (true, true): L10n.format("{1} · today completes this week", count)
        case (true, false): L10n.format("{1} · today completes this week's strength", count)
        default: L10n.format("{1} · today completes this week's running", count)
        }
    }

    private static func session(_ today: Today, progress: WeekProgress, format: Format) -> Session? {
        if let strength = today.strength, strength.status == nil {
            let minutes = today.strengthMinutes.map { L10n.format("~{1} min", $0) }
            let detail = [today.strengthDetail.flatMap { $0.isEmpty ? nil : $0 }, minutes].compactMap { $0 }
            return Session(
                kind: .strength, title: strength.title, detail: detail.isEmpty ? nil : detail.joined(separator: " · "),
                tag: .today, originalTitle: nil, occurrence: strength.occurrence
            )
        }
        guard let run = today.runs.first(where: { $0.status == nil }) else { return nil }
        guard let adjustment = today.adjustedRun else {
            return Session(
                kind: .run, title: run.title, detail: nil, tag: .today, originalTitle: nil,
                occurrence: run.occurrence
            )
        }
        return Session(
            kind: .run, title: L10n.format("Easy run · {1} min", adjustment.minutes), detail: nil, tag: .adjusted,
            originalTitle: adjustment.original.calendarTitle(format: format), occurrence: run.occurrence
        )
    }
}

extension TodayModel {
    /// The blocks Today may stack (ADR-0041, rule 3). Everything else lives on a pushed screen.
    public enum Block: Hashable, Sendable { case hero, scheduledPlan, pendingPrompt, linkRow }

    /// The most blocks Today shows at once.
    public static let blockBudget = 4

    public var visibleBlocks: [Block] { visibleBlocks(continuing: nil) }

    public func visibleBlocks(continuing workout: WorkoutContinuation?) -> [Block] {
        guard showsTrainingGuidance else { return [.hero, .linkRow] }
        var blocks: [Block] = [.hero]
        if yourWeek != nil || scheduledStrengthToday != nil || !scheduledRunsToday.isEmpty
            || !optionalRoutineExtras.isEmpty || !recordedCardioThisWeek.isEmpty || cycleWeekLine != nil {
            blocks.append(.scheduledPlan)
        }
        if pendingPrompt(continuing: workout) != nil { blocks.append(.pendingPrompt) }
        if !links.isEmpty { blocks.append(.linkRow) }
        return blocks
    }
}
