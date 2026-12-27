import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

/// Real progress through the athlete's own plan (ADR-0041 rule 7): sessions done this week and the week of the block.
/// Nothing is invented: without a plan there is no progress to show.
public struct PlanProgress: Hashable, Sendable {
    public struct Line: Hashable, Sendable {
        /// "This week: 3 of 4 sessions" or "Block: week 2 of 5".
        public let title: String
        /// What VoiceOver reads: "3 of 4 sessions done this week".
        public let accessibilityLabel: String
        /// Bar value from 0 to 1. Always shown with `title`, never alone.
        public let fraction: Double?
        /// The strength and run shares of the bar, from 0 to 1 (the week's lines; the block has no split).
        public var strengthSegment: Double
        public var runSegment: Double

        init(
            title: String, accessibilityLabel: String, fraction: Double?,
            strengthSegment: Double? = nil, runSegment: Double = 0
        ) {
            self.title = title
            self.accessibilityLabel = accessibilityLabel
            self.fraction = fraction
            self.strengthSegment = strengthSegment ?? fraction ?? 0
            self.runSegment = runSegment
        }
    }

    public let week: Line?
    public let block: Line?
    /// The lines to show, week first.
    public var lines: [Line] { [week, block].compactMap { $0 } }

    /// What the week's count reads: the dated entries, the sessions logged and the current block's weekly target.
    struct Schedule {
        var strength: [PlannedStrength] = []
        var runs: [PlannedRun] = []
        var sessions: [StrengthSession] = []
        var blockWeek: (planned: Int, done: Int)?
    }

    /// The count and the block week come from `WeekProgress`, the answer Today shares (ADR-0042).
    static func make(_ schedule: Schedule, currentBlock: TrainingBlock?, now: Date, calendar: Calendar) -> Self? {
        let progress = StrengthPlanningAssessment.calendar(
            .init(
                strength: schedule.strength, runs: schedule.runs, sessions: schedule.sessions,
                blockWeek: schedule.blockWeek, currentBlock: currentBlock
            ), now: now, calendar: calendar
        )
        return make(progress.progress, calendar: calendar)
    }

    static func make(_ progress: WeekProgress?, calendar: Calendar, strengthAvailable: Bool = true) -> Self? {
        let week = progress.flatMap { weekLine($0, strengthAvailable: strengthAvailable) }
        let block = progress?.block.map { blockLine($0, calendar: calendar) }
        guard week != nil || block != nil else { return nil }
        return Self(week: week, block: block)
    }

    private static func weekLine(_ progress: WeekProgress, strengthAvailable: Bool) -> Line? {
        let planned = progress.runsPlanned + (strengthAvailable ? progress.strengthPlanned : 0)
        let done = progress.runsDone + (strengthAvailable ? progress.strengthDone : 0)
        if !strengthAvailable, progress.strengthPlanned > 0, planned == 0 {
            let message = L10n.text("Strength history unavailable")
            return Line(title: message, accessibilityLabel: message, fraction: nil)
        }
        guard planned > 0 else { return nil }
        let fraction = min(1, Double(done) / Double(planned))
        let hasSplit = progress.strengthPlanned + progress.runsPlanned > 0
        let title = strengthAvailable
            ? L10n.format("This week: {1} of {2} sessions", done, planned)
            : L10n.format("Strength history unavailable · {1} of {2} runs", done, planned)
        return Line(
            title: title,
            accessibilityLabel: strengthAvailable
                ? L10n.format("{1} of {2} sessions done this week", done, planned) : title,
            fraction: fraction,
            strengthSegment: hasSplit && strengthAvailable
                ? min(1, Double(progress.strengthDone) / Double(planned)) : 0,
            runSegment: hasSplit ? min(1, Double(progress.runsDone) / Double(planned)) : 0
        )
    }

    private static func blockLine(_ block: WeekProgress.BlockWeek, calendar: Calendar) -> Line {
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).day().month(.abbreviated).year()
        let start = block.start.startDate(in: calendar).formatted(style)
        let end = block.end.startDate(in: calendar).formatted(style)
        return Line(
            title: L10n.format("Block: week {1} of {2} · {3}–{4}", block.week, block.weeks, start, end),
            accessibilityLabel: L10n.format(
                "Week {1} of {2} of the block, {3} to {4}", block.week, block.weeks, start, end
            ),
            fraction: Double(block.week) / Double(block.weeks)
        )
    }
}

public struct PlanWeekDay: Identifiable, Hashable, Sendable {
    public let id: CalendarDay
    public let initial: String
    public let state: WeekDayState
    public let runBadge: WeekRunBadge?
    public let recordedSports: [RecordedSport]
    public let isToday: Bool
    public let accessibilityLabel: String

    init(_ day: WeekProgress.Day, recorded: [RecordedSport], calendar: Calendar) {
        id = day.day
        let date = day.day.startDate(in: calendar)
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
        initial = date.formatted(style.weekday(.narrow))
        let weekday = date.formatted(style.weekday(.wide))
        // The sports of the day, as Today lists them: what the week counted as done, and the recorded ones.
        var sports = Set(recorded)
        if day.done == .strength || day.done == .both { sports.insert(.strength) }
        if day.done == .run || day.done == .both { sports.insert(.running) }
        recordedSports = RecordedSport.orderedUnique(sports)
        state = day.displayState(recorded: recordedSports)
        runBadge = day.displayRunBadge(recorded: recordedSports)
        isToday = day.isToday
        accessibilityLabel = state.accessibilityLabel(
            weekday: weekday, isToday: day.isToday, recorded: recordedSports, runBadge: runBadge
        )
    }

    public init(
        id: CalendarDay, initial: String, state: WeekDayState, isToday: Bool, accessibilityLabel: String,
        runBadge: WeekRunBadge? = nil, recordedSports: [RecordedSport] = []
    ) {
        self.id = id
        self.initial = initial
        self.state = state
        self.runBadge = runBadge
        self.recordedSports = recordedSports
        self.isToday = isToday
        self.accessibilityLabel = accessibilityLabel
    }
}

extension PlanModel {
    func declaredCalendarBlock(at date: Date) -> TrainingBlock? {
        let today = CalendarDay(date, calendar: calendar)
        return PlanSchedule.runningBlock(profile.declaredBlocks, today: today, calendar: calendar)
    }

    public var weekDays: [PlanWeekDay] {
        weekProgress?.days.map {
            PlanWeekDay($0, recorded: recordedSports(on: $0.day), calendar: calendar)
        } ?? []
    }

    /// This week's sessions and the block's week, for the top of Plan. `nil` without a plan.
    public var progress: PlanProgress? {
        PlanProgress.make(weekProgress, calendar: calendar, strengthAvailable: weekSessionsAvailable)
    }

    /// The card that opens "Current block": the block, its week, this week's sessions split by activity and one line.
    public var blockSummary: PlanBlockSummary {
        let since = currentBlockStart.map {
            L10n.format(
                "Since {1}",
                $0.formatted(Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).day().month().year())
            )
        }
        return PlanBlockSummary(
            title: currentBlockTitle, since: since, week: progress?.week, block: progress?.block
        )
    }

    public var completedTrainingCalendarRows: [CompletedTrainingCalendarRow] {
        let now = now
        let runs = completedCalendarRuns(through: now)
        let days = Set(weekProgress(through: now, runs: runs)?.days.map(\.day) ?? [])
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).day().month(.abbreviated).year()

        let strength = weekSessions.filter { $0.isCompleted(through: now) }.map { session in
            (session.startedAt, CompletedTrainingCalendarRow(
                id: "strength:\(session.id)", title: session.name,
                date: session.startedAt.formatted(style), isRun: false, reference: .strength(session.id)
            ))
        }
        let running = runs.map { run in
            (run.startedAt, CompletedTrainingCalendarRow(
                id: "run:\(run.source.rawValue):\(run.id)", title: run.name ?? L10n.text("Run"),
                date: run.startedAt.formatted(style), isRun: true, reference: .run(run)
            ))
        }
        return (strength + running)
            .filter { days.contains(CalendarDay($0.0, calendar: calendar)) }
            .sorted { $0.0 > $1.0 }
            .map { $0.1 }
    }

    func completedCalendarRuns(through now: Date) -> [RunActivity] {
        let linked = profile.goal?.scheduledRuns.filter { $0.purpose != .rest && !$0.isPostponed }
            .compactMap(\.completion) ?? []
        let missing = linked.filter { completion in !recentRuns.contains(where: { completion.matches($0) }) }
        let snapshots = missing.map { completion in
            RunActivity(
                id: completion.activityID, source: completion.source, startedAt: completion.startedAt,
                durationSeconds: completion.durationSeconds, distanceMeters: completion.distanceMeters ?? 0
            )
        }
        return (recentRuns + snapshots).filter { run in
            run.durationSeconds.isFinite && run.durationSeconds >= 0
                && run.startedAt.addingTimeInterval(run.durationSeconds) <= now
        }
    }

    private var weekProgress: WeekProgress? {
        let now = now
        return weekProgress(through: now, runs: completedCalendarRuns(through: now))
    }

    /// Required strength from the block fallback that has no dated strength entries in this calendar week.
    /// Keep this separate from the block's next rotation slot: that slot follows block-week and window rules.
    public var undatedStrengthRemainingCount: Int? {
        guard weekSessionsAvailable, pendingBlockStrength == nil else { return nil }
        return StrengthPlanningAssessment.calendar(weekProgress).strength.undatedRequiredRemaining
    }

    func weekProgress(through now: Date, runs: [RunActivity], weekContaining: Date? = nil) -> WeekProgress? {
        let goal = profile.goal.flatMap { $0.kind == .hybrid ? $0 : nil }
        var inputs = WeekProgress.Inputs(
            strength: goal?.scheduledStrength ?? [], runs: goal?.scheduledRuns ?? [],
            sessions: weekSessions, recordedRuns: runs, restDays: profile.restDays,
            currentBlock: declaredCalendarBlock(at: now),
            blockPeriodEnd: declaredCalendarBlock(at: now).flatMap {
                PlanSchedule.effectiveEnd(of: $0, among: profile.declaredBlocks, calendar: calendar)
            },
            recordedCardioDays: recentCardioDays
        )
        let days = Set(inputs.strength.map(\.day))
        inputs.optionalStrengthByDay = Dictionary(uniqueKeysWithValues: days.map { day in
            let block = PlanSchedule.runningBlock(profile.declaredBlocks, today: day, calendar: calendar)
            return (day, Set(block?.optionalRoutineIDs ?? []))
        })
        inputs.sessionsAvailable = weekSessionsAvailable
        return WeekProgress.make(inputs, now: now, calendar: calendar, weekContaining: weekContaining)
    }
}

/// What the "Current block" screen says first (issue #441). Display values only.
public struct PlanBlockSummary: Hashable, Sendable {
    /// "Hypertrophy (detected)", or "No training logged yet." without a block.
    public let title: String
    /// "Block: week 2 of 5".
    public let blockLine: String?
    /// "Since 3 Nov 2026".
    public let since: String?
    /// "This week: 3 of 4 sessions"; `nil` without a dated plan.
    public let weekLine: String?
    /// Strength and run shares of the week's bar; the bar is hidden when `hasBar` is false.
    public let strengthSegment: Double
    public let runSegment: Double
    public let hasBar: Bool
    /// One sentence for VoiceOver.
    public let accessibilityLabel: String

    init(title: String?, since: String?, week: PlanProgress.Line?, block: PlanProgress.Line?) {
        self.title = title ?? L10n.text("No training logged yet.")
        blockLine = block?.title
        self.since = title == nil ? nil : since
        hasBar = week?.fraction != nil
        weekLine = week?.title
        strengthSegment = week?.strengthSegment ?? 0
        runSegment = week?.runSegment ?? 0
        let spoken = [
            self.title, block?.accessibilityLabel, self.since, week?.accessibilityLabel
        ]
        accessibilityLabel = spoken.compactMap { $0 }.joined(separator: ", ")
    }
}
