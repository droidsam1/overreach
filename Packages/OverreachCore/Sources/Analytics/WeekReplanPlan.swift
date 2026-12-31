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
    var effortReviews: [WeekReplanner.EffortReview] = []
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

    /// The first available day two to seven days after the run, preserving run/run and race spacing and
    /// requiring compatibility with planned and recorded strength through the shared residual-fatigue model.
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
            // Keep run/run and race spacing; strength compatibility comes from the shared model.
            candidate.setStrengthSchedule([])
            if EasyRunAdvisor.canReschedule(run, to: current, goal: candidate, calendar: calendar),
               ConcurrentFatigue.compatibility(
                   of: .init(day: current, kind: .run(hard: ConcurrentFatigue.isHard(run.purpose))),
                   with: fatigueSessions(excluding: run.id, runs: candidate.scheduledRuns), calendar: calendar
               ).verdict == .compatible {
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

    /// The first available, unoccupied strength day with fully compatible residual fatigue.
    func strengthTarget(for entry: PlannedStrength) -> CalendarDay? {
        let last = day(settings.missedLookbackDays, from: entry.day)
        var current = today
        while current <= last {
            defer { current = day(1, from: current) }
            guard !inputs.unavailableDays.contains(current),
                  !goal.scheduledStrength.contains(where: { $0.id != entry.id && $0.day == current }),
                  !races.contains(current), !races.contains(day(1, from: current)) else { continue }
            let doneToday = current == today && inputs.sessions.contains {
                CalendarDay($0.startedAt, calendar: calendar) == today
            }
            guard !doneToday else { continue }
            if ConcurrentFatigue.compatibility(
                of: .init(day: current, kind: .strength(legs: plannedLegDemand(entry.routineID))),
                with: fatigueSessions(excluding: entry.id, runs: goal.scheduledRuns), calendar: calendar
            ).verdict == .compatible {
                return current
            }
        }
        return nil
    }

    /// Planned loads are unknown (ADR-0060). Missing routine details conservatively count as moderate legs.
    func plannedLegDemand(_ routineID: UUID?) -> ConcurrentFatigue.LegDemand {
        guard let routine = inputs.routines.first(where: { $0.id == routineID }),
              !routine.exerciseIDs.isEmpty else { return .moderate }
        let lower = ConcurrentFatigue.lowerBodyExercises(inputs.exercises)
        let known = Set(inputs.exercises.map(\.id))
        return routine.exerciseIDs.contains { lower.contains($0) || !known.contains($0) } ? .moderate : .none
    }

    func fatigueSessions(excluding id: UUID, runs: [PlannedRun]) -> [ConcurrentFatigue.Session] {
        let lower = ConcurrentFatigue.lowerBodyExercises(inputs.exercises)
        let strength = inputs.sessions.map { ConcurrentFatigue.session($0, lowerBody: lower, calendar: calendar) }
        let recorded = inputs.recordedRuns.map { run in
            ConcurrentFatigue.session(run, carryover: RunCarryover.assessment(
                run: run, recentRuns: inputs.recordedRuns, checkIn: nil, nextSessionStart: nil
            ), calendar: calendar)
        }
        let plannedStrength = pendingStrength().filter { $0.id != id }.map {
            ConcurrentFatigue.Session(day: $0.day, kind: .strength(legs: plannedLegDemand($0.routineID)))
        }
        let plannedRuns = pendingRuns(runs).filter { $0.id != id }.map {
            ConcurrentFatigue.Session(day: $0.day, kind: .run(hard: ConcurrentFatigue.isHard($0.purpose)))
        }
        return strength + recorded + plannedStrength + plannedRuns
    }

    /// Planned strength still to be done: not a rest day, and its routine not yet done on its day.
    func pendingStrength() -> [PlannedStrength] {
        goal.scheduledStrength.filter { entry in
            entry.routineID != nil && entry.day >= today && !inputs.sessions.contains { session in
                session.routineID == entry.routineID
                    && CalendarDay(session.startedAt, calendar: calendar) == entry.day
            }
        }
    }

    /// Planned runs still to be done: nothing completed, linked or recorded on their day.
    func pendingRuns(_ runs: [PlannedRun]) -> [PlannedRun] {
        runs.filter { entry in
            entry.day >= today && !entry.isPostponed && entry.completion == nil && entry.purpose != .rest
                && !inputs.recordedRuns.contains { run in CalendarDay(run.startedAt, calendar: calendar) == entry.day }
        }
    }

    // MARK: Changes

    mutating func move(_ run: PlannedRun, to target: CalendarDay, reason: Reason) {
        let raceWeek = races.contains { $0 >= target && $0 <= day(settings.raceLongRunDays, from: target) }
        let replaced = goal.scheduledRuns.first {
            $0.day == target && $0.id != run.id && !$0.isPostponed && $0.completion == nil
        }?.durationMinutes
        if WeekReplanner.isQuality(run), raceWeek || replaced != nil {
            let recent = inputs.recordedRuns.filter {
                let date = CalendarDay($0.startedAt, calendar: calendar)
                return date < today && date >= day(-settings.effortHistoryDays)
            }
            let latest = recent.map { CalendarDay($0.startedAt, calendar: calendar) }.max()
            let comparable = recent.filter { activity in
                guard CalendarDay(activity.startedAt, calendar: calendar) >= day(-settings.comparableEffortDays),
                      let report = inputs.effortReports.first(where: { $0.matches(activity) }),
                      let effort = report.validRPE, effort >= settings.comparableRPE,
                      let minutes = run.durationMinutes else { return false }
                return activity.durationSeconds >= Double(minutes * 60)
            }.map { Int($0.durationSeconds / 60) }.max()
            let gap = latest.flatMap {
                calendar.dateComponents([.day], from: $0.startDate(in: calendar),
                                        to: today.startDate(in: calendar)).day
            }
            effortReviews.append(.init(runID: run.id, raceWeek: raceWeek, daysSinceRun: gap,
                                       comparableMinutes: comparable,
                                       proposedMinutes: run.durationMinutes, replacedMinutes: replaced))
        }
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
