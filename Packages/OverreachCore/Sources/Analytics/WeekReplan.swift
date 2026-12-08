import Domain
import Foundation

/// A proposed rest-of-week plan after the week went off script (ADR-0057, `week-replan`): missed sessions, several
/// amber or red days, or the end of an illness. Pure and deterministic. It moves, eases or postpones planned entries;
/// it never adds sessions and never makes up missed volume by cramming. Applying it needs the athlete's confirmation;
/// declining keeps the plan as it is. Identities, first dates and links to recordings stay (ADR-0040, ADR-0018).
public enum WeekReplanner {
    public static let evidence = EvidenceReference(key: "week-replan", level: .heuristic)
    public static let missedSessionEvidence = EvidenceReference(key: "missed-session-handling", level: .limited)
    /// Spacing reused from the hybrid rules (`EasyRunAdvisor.canReschedule`, `LowerBodyLoad`).
    public static let spacingEvidence = EvidenceReference(key: "hybrid-priority-spacing", level: .heuristic)

    /// How much a planned session matters for the athlete's goal this week.
    public enum Priority: Int, Comparable, Hashable, Sendable {
        /// Taken when the week is busy: never missed, never moved.
        case optional
        /// Kept when it fits; a missed one is not made up.
        case supporting
        /// Protected: a missed one moves to a free, well-spaced day when there is one.
        case key

        public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    public struct Settings: Hashable, Sendable {
        /// Days back that a missed session can still be moved forward.
        public var missedLookbackDays = 6
        /// Consecutive amber or red days that trigger a re-plan.
        public var lowReadinessDays = 3
        /// Quality runs within this many days of a low-readiness streak or the end of an illness are eased or moved.
        public var protectedDaysAfterTrigger = 2
        /// Days after the last sick day whose quality runs are eased, not moved.
        public var illnessEaseDays = 2
        /// An eased run is an easy run of at most this many minutes (`easy-run-example`).
        public var easedMaximumMinutes = 30
        /// No long run is moved into this many days before a race; no quality run into `raceQualityDays`.
        public var raceLongRunDays = 7
        public var raceQualityDays = 2

        public init() {}
    }

    public struct Inputs: Sendable {
        public var goal: TrainingGoal
        /// Completed strength sessions of the last weeks; a dated entry is done when its routine was done on its day
        /// or later.
        public var sessions: [StrengthSession]
        /// Recorded runs; a planned run with a recording on its day is not missed even when it is not linked yet.
        public var recordedRuns: [RunActivity]
        /// The readiness light of recent days, today included when known.
        public var readiness: [CalendarDay: ReadinessLevel]
        /// Days the athlete checked in as sick.
        public var sickDays: Set<CalendarDay>
        /// The athlete reported unusual stress: missed key sessions are let go instead of moved.
        public var lifeStress: Bool
        /// Days the athlete cannot train. Nothing moves onto them.
        public var unavailableDays: Set<CalendarDay>

        public init(
            goal: TrainingGoal, sessions: [StrengthSession] = [], recordedRuns: [RunActivity] = [],
            readiness: [CalendarDay: ReadinessLevel] = [:], sickDays: Set<CalendarDay> = [], lifeStress: Bool = false,
            unavailableDays: Set<CalendarDay> = []
        ) {
            self.goal = goal
            self.sessions = sessions
            self.recordedRuns = recordedRuns
            self.readiness = readiness
            self.sickDays = sickDays
            self.lifeStress = lifeStress
            self.unavailableDays = unavailableDays
        }
    }

    public enum Trigger: Hashable, Sendable {
        case missedRun(id: UUID, day: CalendarDay)
        case missedStrength(id: UUID, day: CalendarDay)
        case lowReadiness(days: Int)
        case illnessEnded(lastSickDay: CalendarDay)
    }

    public enum Change: Hashable, Sendable {
        /// A key run moves to a free day; it keeps its identity and first date.
        case moveRun(id: UUID, from: CalendarDay, to: CalendarDay)
        /// A quality run becomes an easy run of `minutes` on the same day.
        case easeRun(id: UUID, day: CalendarDay, from: PlannedRun.Purpose, minutes: Int)
        /// A supporting run gives its day to a moved key session; it stays in the plan as postponed.
        case postponeRun(id: UUID, day: CalendarDay)
        /// A key strength session moves to a free day.
        case moveStrength(id: UUID, routineID: UUID, from: CalendarDay, to: CalendarDay)
    }

    /// Why a change or a decision was made, for the explanation.
    public enum Reason: Hashable, Sendable {
        case missedKeySession
        case lowReadiness(days: Int)
        case backFromIllness
        case makesRoomForKeySession
        /// A missed session that is not made up, and why.
        case notMadeUp(id: UUID, day: CalendarDay, because: NotMadeUp)
    }

    public enum NotMadeUp: Hashable, Sendable {
        /// Easy and supporting sessions are let go: making up volume adds fatigue, not fitness.
        case supporting
        /// No free day keeps the spacing from other hard sessions and races.
        case noFreeDay
        /// A long run is not added in the days before a race.
        case raceSoon
        /// Missed during an illness: come back gradually instead.
        case illness
        /// The athlete reported unusual stress.
        case lifeStress
    }

    public struct Proposal: Hashable, Sendable {
        public let triggers: [Trigger]
        public let changes: [Change]
        public let reasons: [Change: Reason]
        /// Missed sessions that stay missed, with the reason.
        public let notMadeUp: [Reason]
        /// The whole schedule after the changes, entries in their original order.
        public let runs: [PlannedRun]
        public let strength: [PlannedStrength]

        public var evidence: [EvidenceReference] {
            [WeekReplanner.evidence, WeekReplanner.missedSessionEvidence, WeekReplanner.spacingEvidence]
        }

        /// Stable across recomputation of the same situation, so a declined proposal can be remembered.
        public var key: String {
            changes.map { change in
                switch change {
                case let .moveRun(id, from, to): "move:\(id):\(from):\(to)"
                case let .easeRun(id, day, _, minutes): "ease:\(id):\(day):\(minutes)"
                case let .postponeRun(id, day): "postpone:\(id):\(day)"
                case let .moveStrength(id, _, from, to): "lift:\(id):\(from):\(to)"
                }
            }.sorted().joined(separator: "|")
        }

        /// The goal with the proposed schedule. Applying the same proposal twice gives the same goal.
        public func applied(to goal: TrainingGoal) -> TrainingGoal {
            var updated = goal
            updated.setRunningSchedule(runs)
            updated.setStrengthSchedule(strength)
            return updated
        }
    }

    // MARK: - Priority

    /// Races are always key. Quality runs are key unless strength comes first; dated strength is key unless running
    /// comes first. Easy runs support; optional runs are optional.
    public static func priority(of run: PlannedRun, goal: TrainingGoal) -> Priority {
        if run.isOptional || run.purpose == .rest { return .optional }
        if run.purpose == .race { return .key }
        if isQuality(run) { return goal.effectivePriority == .strength ? .supporting : .key }
        return .supporting
    }

    public static func priority(of entry: PlannedStrength, goal: TrainingGoal) -> Priority {
        guard entry.routineID != nil else { return .optional }
        return goal.effectivePriority == .running ? .supporting : .key
    }

    static func isQuality(_ run: PlannedRun) -> Bool {
        [.intervals, .tempo, .threshold, .long].contains(run.purpose)
    }

    // MARK: - Proposal

    /// `nil` when nothing needs to change, or while the athlete is sick (the illness pathway decides then).
    public static func propose(
        _ inputs: Inputs, today: CalendarDay, calendar: Calendar = .current, settings: Settings = .init()
    ) -> Proposal? {
        guard !inputs.sickDays.contains(today) else { return nil }
        var plan = Plan(goal: inputs.goal, inputs: inputs, today: today, calendar: calendar, settings: settings)
        plan.handleIllnessEnd()
        plan.handleLowReadiness()
        plan.handleMissedSessions()
        guard !plan.changes.isEmpty else { return nil }
        return Proposal(
            triggers: plan.triggers, changes: plan.changes, reasons: plan.reasons, notMadeUp: plan.notMadeUp,
            runs: plan.goal.scheduledRuns, strength: plan.goal.scheduledStrength
        )
    }

    /// The working state of one proposal.
    private struct Plan {
        var goal: TrainingGoal
        let inputs: Inputs
        let today: CalendarDay
        let calendar: Calendar
        let settings: Settings
        var triggers: [Trigger] = []
        var changes: [Change] = []
        var reasons: [Change: Reason] = [:]
        var notMadeUp: [Reason] = []
        /// Runs changed already: each entry changes at most once per proposal.
        var touched: Set<UUID> = []

        init(goal: TrainingGoal, inputs: Inputs, today: CalendarDay, calendar: Calendar, settings: Settings) {
            self.goal = goal
            self.inputs = inputs
            self.today = today
            self.calendar = calendar
            self.settings = settings
        }

        func day(_ offset: Int, from day: CalendarDay? = nil) -> CalendarDay {
            (day ?? today).adding(days: offset, calendar: calendar)
        }

        var lastSickDay: CalendarDay? {
            inputs.sickDays.filter { $0 < today && $0 >= day(-7) }.max()
        }

        var races: [CalendarDay] {
            goal.scheduledRuns.filter { $0.purpose == .race && !$0.isPostponed }.map(\.day)
                + (goal.targetDate.map { [$0] } ?? [])
        }

        /// Pending quality runs (not races) in the next `days` days, today included.
        func upcomingQuality(days: Int) -> [PlannedRun] {
            goal.scheduledRuns.filter {
                isQuality($0) && $0.completion == nil && !$0.isPostponed && !$0.isOptional
                    && $0.day >= today && $0.day < day(days) && !touched.contains($0.id)
            }
        }

        // MARK: Triggers

        mutating func handleIllnessEnd() {
            guard let last = lastSickDay else { return }
            triggers.append(.illnessEnded(lastSickDay: last))
            let end = day(settings.illnessEaseDays, from: last)
            for run in upcomingQuality(days: settings.illnessEaseDays + 1) where run.day <= end {
                ease(run, reason: .backFromIllness)
            }
        }

        mutating func handleLowReadiness() {
            var streak = 0
            var cursor = inputs.readiness[today] == nil ? day(-1) : today
            while let level = inputs.readiness[cursor], level == .amber || level == .red {
                streak += 1
                cursor = day(-1, from: cursor)
            }
            guard streak >= settings.lowReadinessDays else { return }
            triggers.append(.lowReadiness(days: streak))
            let reason = Reason.lowReadiness(days: streak)
            for run in upcomingQuality(days: settings.protectedDaysAfterTrigger) {
                // Keep the key session for a later, fresher day when one fits; otherwise make it easy.
                if WeekReplanner.priority(of: run, goal: goal) == .key, !inputs.lifeStress,
                   let target = moveTarget(for: run, earliest: day(settings.protectedDaysAfterTrigger)) {
                    move(run, to: target, reason: reason)
                } else {
                    ease(run, reason: reason)
                }
            }
        }

        mutating func handleMissedSessions() {
            let window = day(-settings.missedLookbackDays)...day(-1)
            let sick = lastSickDay
            for run in goal.scheduledRuns where window.contains(run.day) && isMissed(run) {
                triggers.append(.missedRun(id: run.id, day: run.day))
                if let because = letGo(WeekReplanner.priority(of: run, goal: goal), sick: sick)
                    ?? (run.purpose == .long && raceSoon(within: settings.raceLongRunDays) ? .raceSoon : nil) {
                    notMadeUp.append(.notMadeUp(id: run.id, day: run.day, because: because))
                } else if let target = moveTarget(for: run, earliest: today) {
                    move(run, to: target, reason: .missedKeySession)
                } else {
                    let because: NotMadeUp = raceSoon(within: settings.raceLongRunDays) ? .raceSoon : .noFreeDay
                    notMadeUp.append(.notMadeUp(id: run.id, day: run.day, because: because))
                }
            }
            for entry in goal.scheduledStrength where window.contains(entry.day) && isMissed(entry) {
                triggers.append(.missedStrength(id: entry.id, day: entry.day))
                if let because = letGo(WeekReplanner.priority(of: entry, goal: goal), sick: sick) {
                    notMadeUp.append(.notMadeUp(id: entry.id, day: entry.day, because: because))
                } else if let target = strengthTarget(for: entry) {
                    moveStrength(entry, to: target)
                } else {
                    notMadeUp.append(.notMadeUp(id: entry.id, day: entry.day, because: .noFreeDay))
                }
            }
        }

        /// Why a missed session is let go before looking for a day, or `nil` when it may move.
        func letGo(_ priority: Priority, sick: CalendarDay?) -> NotMadeUp? {
            // After an illness the way back is gradual: nothing is made up (`illness-return`).
            if sick != nil { return .illness }
            if priority != .key { return .supporting }
            return inputs.lifeStress ? .lifeStress : nil
        }

        // MARK: Missed

        func isMissed(_ run: PlannedRun) -> Bool {
            guard run.purpose != .rest, run.purpose != .race, !run.isOptional, !run.isPostponed,
                  run.completion == nil, !touched.contains(run.id) else { return false }
            let ranThatDay = inputs.recordedRuns.contains { CalendarDay($0.startedAt, calendar: calendar) == run.day }
            return !ranThatDay
        }

        func isMissed(_ entry: PlannedStrength) -> Bool {
            guard let routine = entry.routineID else { return false }
            // Done that day or later (an unplanned catch-up already happened): not missed.
            return !inputs.sessions.contains { session in
                session.routineID == routine && CalendarDay(session.startedAt, calendar: calendar) >= entry.day
                    && session.endedAt != nil
            }
        }

        func raceSoon(within days: Int) -> Bool {
            races.contains { $0 >= today && $0 < day(days) }
        }

        // MARK: Targets

        /// The first day from `earliest` where a key run keeps its spacing (`EasyRunAdvisor.canReschedule`: two to
        /// seven days after its date, a free day around other quality runs, races and, unless running comes first,
        /// dated strength), off unavailable days and clear of the days before a race.
        func moveTarget(for run: PlannedRun, earliest: CalendarDay) -> CalendarDay? {
            var candidate = goal
            // A supporting run on the target day gives way, so judge the day without it.
            let first = max(earliest, day(2, from: run.day))
            let last = day(7, from: run.day)
            guard first <= last else { return nil }
            var current = first
            while current <= last {
                defer { current = day(1, from: current) }
                guard !inputs.unavailableDays.contains(current), clearOfRaces(current, run: run) else { continue }
                candidate.setRunningSchedule(goal.scheduledRuns.filter {
                    !($0.day == current && WeekReplanner.priority(of: $0, goal: goal) < .key && $0.completion == nil)
                })
                let hasStrength = goal.scheduledStrength.contains { $0.day == current && $0.routineID != nil }
                guard !(hasStrength && goal.effectivePriority != .running) else { continue }
                if EasyRunAdvisor.canReschedule(run, to: current, goal: candidate, calendar: calendar) {
                    return current
                }
            }
            return nil
        }

        /// With a race ahead, the race is the key session: a moved run stays before it, clear of its last days.
        func clearOfRaces(_ target: CalendarDay, run: PlannedRun) -> Bool {
            let days = run.purpose == .long ? settings.raceLongRunDays : settings.raceQualityDays
            return !races.contains { race in race >= today && target >= day(-days, from: race) }
        }

        /// A free day from today to the end of the lookback window ahead: no other dated strength that day or next to
        /// it, no quality run or race the day after or the same day (`concurrent-lower-body-run`), unless running
        /// comes first.
        // TODO(#507): use the session-compatibility / residual-fatigue API once it exists instead of these checks.
        func strengthTarget(for entry: PlannedStrength) -> CalendarDay? {
            let last = day(settings.missedLookbackDays, from: entry.day)
            var current = today
            while current <= last {
                defer { current = day(1, from: current) }
                guard !inputs.unavailableDays.contains(current) else { continue }
                let neighbours = day(-1, from: current)...day(1, from: current)
                let strengthNearby = goal.scheduledStrength.contains {
                    $0.id != entry.id && $0.routineID != nil && neighbours.contains($0.day)
                }
                let hardRunNearby = goal.scheduledRuns.contains { run in
                    !run.isPostponed && run.completion == nil && (run.purpose == .race || isQuality(run))
                        && (run.day == current || run.day == day(1, from: current))
                }
                let strengthRest = goal.scheduledStrength.contains { $0.day == current && $0.routineID == nil }
                let doneToday = current == today && inputs.sessions.contains {
                    CalendarDay($0.startedAt, calendar: calendar) == today
                }
                if !strengthNearby, !hardRunNearby, !strengthRest, !doneToday, !races.contains(day(1, from: current)) {
                    return current
                }
            }
            return nil
        }

        // MARK: Changes

        mutating func move(_ run: PlannedRun, to target: CalendarDay, reason: Reason) {
            var runs = goal.scheduledRuns
            for index in runs.indices where runs[index].day == target && runs[index].id != run.id
                && runs[index].completion == nil && !runs[index].isPostponed
                && WeekReplanner.priority(of: runs[index], goal: goal) < .key {
                let other = runs[index]
                runs[index] = PlannedRun(
                    id: other.id, day: other.day, purpose: other.purpose, durationMinutes: other.durationMinutes,
                    distanceMeters: other.distanceMeters, prescription: other.prescription,
                    originalDay: other.originalDay, postponed: true, isOptional: other.isOptional
                )
                touched.insert(other.id)
                record(.postponeRun(id: other.id, day: other.day), reason: .makesRoomForKeySession)
            }
            guard let index = runs.firstIndex(where: { $0.id == run.id }) else { return }
            runs[index] = PlannedRun(
                id: run.id, day: target, purpose: run.purpose, durationMinutes: run.durationMinutes,
                distanceMeters: run.distanceMeters, prescription: run.prescription, racePriority: run.racePriority,
                originalDay: run.originalDay ?? run.day, isOptional: run.isOptional
            )
            goal.setRunningSchedule(runs)
            touched.insert(run.id)
            record(.moveRun(id: run.id, from: run.day, to: target), reason: reason)
        }

        mutating func ease(_ run: PlannedRun, reason: Reason) {
            guard !touched.contains(run.id) else { return }
            let minutes = min(settings.easedMaximumMinutes, run.durationMinutes ?? settings.easedMaximumMinutes)
            var runs = goal.scheduledRuns
            guard let index = runs.firstIndex(where: { $0.id == run.id }) else { return }
            let eased = run.easingTo(minutes: minutes)
            guard eased != run else { return }
            runs[index] = eased
            goal.setRunningSchedule(runs)
            touched.insert(run.id)
            record(.easeRun(id: run.id, day: run.day, from: run.purpose, minutes: minutes), reason: reason)
        }

        mutating func moveStrength(_ entry: PlannedStrength, to target: CalendarDay) {
            guard let routine = entry.routineID else { return }
            let strength = goal.scheduledStrength.map {
                $0.id == entry.id ? PlannedStrength(id: entry.id, day: target, routineID: routine) : $0
            }
            goal.setStrengthSchedule(strength)
            record(.moveStrength(id: entry.id, routineID: routine, from: entry.day, to: target),
                   reason: .missedKeySession)
        }

        mutating func record(_ change: Change, reason: Reason) {
            changes.append(change)
            reasons[change] = reason
        }
    }
}
