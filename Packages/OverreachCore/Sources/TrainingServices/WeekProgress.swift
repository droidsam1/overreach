import Analytics
import Domain
import Foundation

/// This week's training, Monday to Sunday, as one shared answer for Today and Plan (ADR-0035, ADR-0042): per day what
/// was done and what is planned, sessions done against planned, and the week of the current block.
///
/// Counting rules (the ones Plan already used):
/// - A dated run is done only when a recording is linked to it (ADR-0040); a dated strength entry when a completed
///   session of its routine was logged that day.
/// - The strip shows watch-recorded strength on its actual day even without a logged routine. A watch cannot
///   identify the routine, so this display does not credit the dated entry or the weekly session count.
/// - Rest entries, postponed runs and optional runs are not planned sessions, so a missed day never shows as a
///   failure. An optional run that was done still shows on its day.
/// - Without dated strength the current block's weekly minimum counts (its target when it gives no range), next to
///   any dated runs; a block with no strength sessions plans none. Sessions of its optional routines do not count.
/// - A past day with neither strength nor a run counts as rest, as does one with rest logged: a completed day,
///   never a missed one. There is no streak.
public struct WeekProgress: Hashable, Sendable {
    /// What a day got done.
    public enum Done: Hashable, Sendable {
        case strength, run, both, restLogged, nothing
    }

    public struct Day: Identifiable, Hashable, Sendable {
        public var id: CalendarDay { day }
        public let day: CalendarDay
        public let isToday: Bool
        public let done: Done
        public let plannedStrength: Bool
        public let plannedRun: Bool
        public let plannedOptionalStrength: Bool
        public let plannedOptionalRun: Bool
        public let missedStrength: Bool
        public let missedRun: Bool
        public let referenceDay: CalendarDay
        /// The day falls inside a deload: fewer sessions are intended, not missed.
        public let isDeload: Bool

        public var isPlanned: Bool { plannedStrength || plannedRun }

        /// The one answer every week strip draws (Today and Plan).
        public var state: WeekDayState {
            switch done {
            case .strength: return .strengthDone
            case .run: return liftState ?? .runDone
            case .both: return .bothDone
            case .restLogged: return .restLogged
            case .nothing:
                if missedStrength || missedRun { return .missed }
                if plannedStrength { return .plannedStrength }
                if plannedRun { return .plannedRun }
                if plannedOptionalStrength { return .plannedOptionalStrength }
                if plannedOptionalRun { return .plannedOptionalRun }
                return .empty
            }
        }

        /// The lift still to show on a day whose run is done. A past optional lift that was skipped is not shown.
        private var liftState: WeekDayState? {
            if missedStrength { return .missed }
            if plannedStrength { return .plannedStrength }
            return plannedOptionalStrength && day >= referenceDay ? .plannedOptionalStrength : nil
        }

        /// The run of a day whose circle shows a lift; `nil` when the circle already is the run, or there is none.
        public var runBadge: WeekRunBadge? {
            let showsLift = switch state {
            case .strengthDone, .bothDone, .plannedStrength, .plannedOptionalStrength: true
            case .missed: missedStrength
            default: false
            }
            guard showsLift else { return nil }
            if done == .run || done == .both { return .done }
            if missedRun { return .missed }
            if plannedRun { return .pending }
            return plannedOptionalRun && day >= referenceDay ? .optional : nil
        }

        public var displayState: WeekDayState {
            if done == .nothing, !isPlanned, !plannedOptionalStrength, !plannedOptionalRun, day < referenceDay {
                return .restImplied
            }
            return state
        }

        /// What a day shows given the sports recorded on it: recorded strength, cycling or swimming never read
        /// as unlogged rest.
        public func displayState(recorded sports: [RecordedSport]) -> WeekDayState {
            if showsRecordedLift(sports) {
                let ran = done == .run || done == .both
                return Self.showingRecordings(displayState, recorded: ran ? sports + [.running] : sports)
            }
            let cardioOnly = !sports.isEmpty && sports.allSatisfy { $0 == .cycling || $0 == .swimming }
            return displayState(recordedCardio: cardioOnly)
        }

        /// A watch cannot identify the planned routine. Show its strength recording when the day has no lift
        /// planned or the planned one was missed, while keeping the weekly count tied to logged sessions.
        private func showsRecordedLift(_ sports: [RecordedSport]) -> Bool {
            let isLogged = done == .strength || done == .both
            return !isLogged && sports.contains(.strength) && (missedStrength || !plannedStrength)
        }

        /// The recorded sports of a day with no logged or pending lift, on the week strips and the hybrid
        /// calendar alike. A lift shows over any run plan, together with a recorded run.
        public static func showingRecordings(
            _ state: WeekDayState, recorded sports: [RecordedSport]
        ) -> WeekDayState {
            if sports.contains(.strength) { return sports.contains(.running) ? .bothDone : .strengthDone }
            guard state == .restImplied || state == .empty, !sports.isEmpty else { return state }
            return sports.contains(.running) ? .runDone : .cardioDone
        }

        public func displayRunBadge(recorded sports: [RecordedSport]) -> WeekRunBadge? {
            guard showsRecordedLift(sports) else { return runBadge }
            if displayState(recorded: sports) == .bothDone { return nil }
            if missedRun { return .missed }
            if plannedRun { return .pending }
            return plannedOptionalRun && day >= referenceDay ? .optional : nil
        }

        /// Include recorded cardio in the display without crediting it to a strength or running assignment.
        public func displayState(recordedCardio: Bool) -> WeekDayState {
            let state = displayState
            return recordedCardio && (state == .restImplied || state == .empty) ? .cardioDone : state
        }
    }

    /// The week of the declared block that contains today.
    public struct BlockWeek: Hashable, Sendable {
        public let focus: TrainingFocus
        public let name: String?
        /// 1-based.
        public let week: Int
        public let weeks: Int
        public let start: CalendarDay
        public let end: CalendarDay
    }

    public struct Inputs: Sendable {
        public var strength: [PlannedStrength]
        public var runs: [PlannedRun]
        public var sessions: [StrengthSession]
        /// Recorded runs, planned or not.
        public var recordedRuns: [RunActivity]
        public var recordedCardioDays: Set<CalendarDay>
        public var restDays: [CalendarDay]
        public var deloadDays: Set<CalendarDay>
        /// The block's weekly target and sessions done, used when no entry is dated this week.
        public var blockWeek: (planned: Int, done: Int)?
        public var currentBlock: TrainingBlock?
        public var optionalStrengthByDay: [CalendarDay: Set<UUID>]?
        public var blockPeriodEnd: CalendarDay?
        public var sessionsAvailable = true

        public init(
            strength: [PlannedStrength] = [], runs: [PlannedRun] = [], sessions: [StrengthSession] = [],
            recordedRuns: [RunActivity] = [], restDays: [CalendarDay] = [], deloadDays: Set<CalendarDay> = [],
            blockWeek: (planned: Int, done: Int)? = nil, currentBlock: TrainingBlock? = nil,
            blockPeriodEnd: CalendarDay? = nil,
            recordedCardioDays: Set<CalendarDay> = [],
            declaredBlocks: [TrainingBlock]? = nil, calendar: Calendar = .current
        ) {
            self.strength = strength
            self.runs = runs
            self.sessions = sessions
            self.recordedRuns = recordedRuns
            self.recordedCardioDays = recordedCardioDays
            self.restDays = restDays
            self.deloadDays = deloadDays
            self.blockWeek = blockWeek
            self.currentBlock = currentBlock
            self.blockPeriodEnd = blockPeriodEnd
            if let declaredBlocks {
                let days = Set(strength.map(\.day))
                optionalStrengthByDay = Dictionary(uniqueKeysWithValues: days.map { day in
                    let block = PlanSchedule.runningBlock(declaredBlocks, today: day, calendar: calendar)
                    return (day, Set(block?.optionalRoutineIDs ?? []))
                })
            }
        }
    }

    /// Seven days, Monday to Sunday (the calendar's week).
    public let days: [Day]
    public let sessionsPlanned: Int
    public let sessionsDone: Int
    public let strengthPlanned: Int
    public let strengthDone: Int
    public let runsPlanned: Int
    public let runsDone: Int
    public let block: BlockWeek?

    /// Whether anything was planned or done this week, logged rest included. Days that are rest only because
    /// nothing happened do not count.
    public var hasActivity: Bool { hasEntries }
    private let hasEntries: Bool

    /// An explicit week includes empty days even without activity. Completion is always evaluated through `now`.
    public static func make(
        _ inputs: Inputs, now: Date, calendar: Calendar = .current, weekContaining: Date? = nil
    ) -> WeekProgress? {
        let today = CalendarDay(now, calendar: calendar)
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: weekContaining ?? now) else {
            return nil
        }
        let start = CalendarDay(interval.start, calendar: calendar)
        let weekDays = (0..<7).map { start.adding(days: $0, calendar: calendar) }
        let inWeek = Set(weekDays)
        let completed = inputs.sessions.filter {
            $0.isCompleted(through: now) && inWeek.contains(CalendarDay($0.startedAt, calendar: calendar))
        }
        let allStrength = inputs.strength.filter { inWeek.contains($0.day) && $0.routineID != nil }
        let plannedStrength = allStrength.filter { !isOptional($0, inputs: inputs) }
        let scheduledRuns = inputs.runs.filter { inWeek.contains($0.day) && $0.purpose != .rest && !$0.isPostponed }
        let plannedRuns = scheduledRuns.filter { !$0.isOptional }

        let strengthDone = plannedStrength.filter { entry in
            completed.contains { session in
                session.routineID == entry.routineID && CalendarDay(session.startedAt, calendar: calendar) == entry.day
            }
        }.count
        let runsDone = plannedRuns.filter { $0.completion != nil }.count
        var strengthTarget = (planned: plannedStrength.count, done: strengthDone)
        // Strength without dates (a rotation) counts by the block's weekly target, next to any dated runs.
        if plannedStrength.isEmpty,
           let target = blockTarget(inputs, completed: completed, inWeek: inWeek, calendar: calendar) {
            strengthTarget = target
        }
        let planned = strengthTarget.planned + plannedRuns.count
        let done = strengthTarget.done + runsDone

        let days = makeDays(inputs, weekDays: weekDays, completed: completed, now: now, calendar: calendar)
        let blockWeek = inputs.currentBlock.flatMap {
            Self.blockWeek($0, today: today, periodEnd: inputs.blockPeriodEnd, calendar: calendar)
        }
        let progress = WeekProgress(
            days: days, sessionsPlanned: planned, sessionsDone: done,
            strengthPlanned: strengthTarget.planned, strengthDone: strengthTarget.done,
            runsPlanned: plannedRuns.count, runsDone: runsDone,
            block: blockWeek,
            hasEntries: planned > 0 || blockWeek != nil
                || !inWeek.isDisjoint(with: inputs.recordedCardioDays)
                || days.contains { $0.done != .nothing }
                || days.contains(where: \.isPlanned)
        )
        return progress.hasActivity || weekContaining != nil ? progress : nil
    }

    private static func makeDays(
        _ inputs: Inputs, weekDays: [CalendarDay], completed: [StrengthSession], now: Date, calendar: Calendar
    ) -> [Day] {
        let today = CalendarDay(now, calendar: calendar)
        let recorded = inputs.recordedRuns.filter { $0.startedAt <= now }
        let linkedRuns = inputs.runs.compactMap(\.completion).filter {
            $0.durationSeconds.isFinite && $0.durationSeconds >= 0
                && $0.startedAt.addingTimeInterval($0.durationSeconds) <= now
        }
        let runDays = Set((recorded.map(\.startedAt) + linkedRuns.map(\.startedAt)).map {
            CalendarDay($0, calendar: calendar)
        })
        let rests = Set(inputs.restDays)
        let sessionDays = Set(completed.map { CalendarDay($0.startedAt, calendar: calendar) })
        let inWeek = Set(weekDays)
        let allStrength = inputs.strength.filter { inWeek.contains($0.day) && $0.routineID != nil }
        let plannedStrength = allStrength.filter { !isOptional($0, inputs: inputs) }
        let scheduledRuns = inputs.runs.filter { inWeek.contains($0.day) && $0.purpose != .rest && !$0.isPostponed }
        return weekDays.map { day -> Day in
            let strength = sessionDays.contains(day)
            let run = runDays.contains(day)
            let outcome: Done = switch (strength, run) {
            case (true, true): .both
            case (true, false): .strength
            case (false, true): .run
            case (false, false): rests.contains(day) ? .restLogged : .nothing
            }
            let optionalRun = scheduledRuns.contains { $0.day == day && $0.isOptional && $0.completion == nil }
            let requiredStrength = plannedStrength.contains { $0.day == day }
            let optionalStrength = allStrength.contains { $0.day == day } && !requiredStrength
            let requiredRun = scheduledRuns.contains { $0.day == day && !$0.isOptional && $0.completion == nil }
            return Day(
                day: day, isToday: day == today, done: outcome,
                plannedStrength: requiredStrength,
                plannedRun: requiredRun,
                plannedOptionalStrength: optionalStrength,
                plannedOptionalRun: optionalRun,
                missedStrength: inputs.sessionsAvailable && day < today && requiredStrength,
                missedRun: day < today && requiredRun, referenceDay: today,
                isDeload: inputs.deloadDays.contains(day)
            )
        }
    }

    private static func isOptional(_ planned: PlannedStrength, inputs: Inputs) -> Bool {
        guard let routineID = planned.routineID else { return false }
        if let byDay = inputs.optionalStrengthByDay {
            return byDay[planned.day]?.contains(routineID) == true
        }
        return inputs.currentBlock?.optionalRoutineIDs.contains(routineID) == true
    }

    /// The weekly target of the running block and the sessions of its routines done this week (any strength
    /// session when the block names no routines).
    private static func blockTarget(
        _ inputs: Inputs, completed: [StrengthSession], inWeek: Set<CalendarDay>, calendar: Calendar
    ) -> (planned: Int, done: Int)? {
        if let blockWeek = inputs.blockWeek { return blockWeek }
        guard let block = inputs.currentBlock, block.isDeclared,
              !block.routineIDs.isEmpty || block.isStrengthRest else { return nil }
        let rotation = Set(block.routineIDs)
        let done = completed.filter { session in
            inWeek.contains(CalendarDay(session.startedAt, calendar: calendar))
                && (session.routineID.map(rotation.contains) ?? false)
        }.count
        return (block.requiredSessionsPerWeek, done)
    }

    private static func blockWeek(
        _ block: TrainingBlock, today: CalendarDay, periodEnd: CalendarDay?, calendar: Calendar
    ) -> BlockWeek? {
        guard block.isDeclared, let weeks = block.plannedWeeks, weeks > 0, block.start <= today else { return nil }
        let elapsed = calendar.dateComponents(
            [.day], from: block.start.startDate(in: calendar), to: today.startDate(in: calendar)
        ).day ?? 0
        let week = elapsed / 7 + 1
        guard week <= weeks else { return nil }
        let start = block.start.adding(days: (week - 1) * 7, calendar: calendar)
        let naturalEnd = start.adding(days: 6, calendar: calendar)
        let end = min(naturalEnd, periodEnd ?? naturalEnd)
        return BlockWeek(
            focus: block.focus, name: block.name, week: week, weeks: weeks,
            start: start, end: end
        )
    }
}
