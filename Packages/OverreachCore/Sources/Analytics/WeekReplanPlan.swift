import Domain
import Foundation

/// The working state of one `WeekReplanner` proposal.
struct WeekReplanPlan {
    typealias Settings = WeekReplanner.Settings
    typealias Inputs = WeekReplanner.Inputs
    typealias Trigger = WeekReplanner.Trigger
    typealias Change = WeekReplanner.Change
    typealias Reason = WeekReplanner.Reason
    typealias NotMadeUp = WeekReplanner.NotMadeUp
    typealias Priority = WeekReplanner.Priority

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
            WeekReplanner.isQuality($0) && $0.completion == nil && !$0.isPostponed && !$0.isOptional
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

    // TODO(#507): use the session-compatibility / residual-fatigue API once it exists instead of these checks.
    /// A free day from today to the end of the lookback window ahead: no other dated strength or strength rest
    /// that day or next to it, no quality run or race that day or the next (`concurrent-lower-body-run`).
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
                !run.isPostponed && run.completion == nil && (run.purpose == .race || WeekReplanner.isQuality(run))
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
        record(.moveRun(id: run.id, from: run.day, target: target), reason: reason)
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
        record(.moveStrength(id: entry.id, routineID: routine, from: entry.day, target: target),
               reason: .missedKeySession)
    }

    mutating func record(_ change: Change, reason: Reason) {
        changes.append(change)
        reasons[change] = reason
    }
}
