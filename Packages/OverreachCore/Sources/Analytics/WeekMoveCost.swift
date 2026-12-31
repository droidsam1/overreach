import Domain
import Foundation

extension WeekReplanner {
    /// A descriptive cost of an offered move. Unknown duration stays unknown.
    public struct MoveCost: Hashable, Sendable {
        public let id: UUID
        public let target: CalendarDay
        public let priority: Priority
        public let displaced: [DisplacedWork]
        public let nextKeyDay: CalendarDay?
        public let nextKeyImpact: ConcurrentFatigue.Verdict
        public let nextKeyAdjacent: Bool
        public let previousKeyAdjacent: Bool
    }

    /// Historical observations of a possible pairing. Planned order and interval remain unknown.
    public struct PairingContext: Hashable, Sendable {
        public let id: UUID
        public let target: CalendarDay
        public let group: RunLiftPairingComparison.Group
        public let pairs: Int
        public let pattern: RunLiftPairingComparison.Pattern
        public let repeatedlyTolerated: Bool
    }

    public struct DisplacedWork: Hashable, Sendable {
        public let id: UUID
        public let minutes: Int?
        public let priority: Priority
    }
}

extension WeekReplanPlan {
    /// Compare only feasible slots. Required work takes precedence over optional work and timing.
    /// No history can make an unsafe slot feasible.
    private func rank(_ cost: WeekReplanner.MoveCost) -> [Int] {
        let required = cost.displaced.filter { $0.priority != .optional }
        return [required.count, required.filter { $0.minutes == nil }.count,
                required.compactMap(\.minutes).reduce(0, +), cost.nextKeyImpact.rawValue,
                (cost.nextKeyAdjacent ? 1 : 0) + (cost.previousKeyAdjacent ? 1 : 0), cost.displaced.count]
    }

    func moveCost(
        id: UUID, target: CalendarDay, priority: WeekReplanner.Priority, kind: ConcurrentFatigue.SessionKind
    ) -> WeekReplanner.MoveCost {
        let displaced = goal.scheduledRuns.filter {
            $0.id != id && $0.day == target && !$0.isPostponed && $0.completion == nil
                && WeekReplanner.priority(of: $0, goal: goal) < .key
        }.sorted { $0.id.uuidString < $1.id.uuidString }.map {
            WeekReplanner.DisplacedWork(id: $0.id, minutes: $0.durationMinutes,
                                      priority: WeekReplanner.priority(of: $0, goal: goal))
        }
        let nextRuns = pendingRuns(goal.scheduledRuns).filter {
            $0.id != id && $0.day > target && WeekReplanner.priority(of: $0, goal: goal) == .key
        }.map { ConcurrentFatigue.Session(day: $0.day, kind: .run(hard: ConcurrentFatigue.isHard($0.purpose))) }
        let nextLifts = pendingStrength().filter {
            $0.id != id && $0.day > target && WeekReplanner.priority(of: $0, goal: goal) == .key
        }.map { ConcurrentFatigue.Session(day: $0.day, kind: .strength(legs: plannedLegDemand($0.routineID))) }
        let nextDay = (nextRuns + nextLifts).map(\.day).min()
        let next = (nextRuns + nextLifts).filter { $0.day == nextDay }
        let impact = next.map {
            ConcurrentFatigue.compatibility(of: $0, with: [.init(day: target, kind: kind)], calendar: calendar).verdict
        }.max() ?? .compatible
        let adjacent = nextDay == day(1, from: target) && demanding(kind) && next.contains { demanding($0.kind) }
        let previousRuns = pendingRuns(goal.scheduledRuns).filter {
            $0.id != id && $0.day == day(-1, from: target) && WeekReplanner.priority(of: $0, goal: goal) == .key
                && ConcurrentFatigue.isHard($0.purpose)
        }
        let previousLifts = pendingStrength().filter {
            $0.id != id && $0.day == day(-1, from: target) && WeekReplanner.priority(of: $0, goal: goal) == .key
                && plannedLegDemand($0.routineID) != .none
        }
        let previous = demanding(kind) && (!previousRuns.isEmpty || !previousLifts.isEmpty)
        return .init(id: id, target: target, priority: priority, displaced: displaced,
                     nextKeyDay: nextDay, nextKeyImpact: impact, nextKeyAdjacent: adjacent,
                     previousKeyAdjacent: previous)
    }

    /// Avoid placing two demanding sessions on consecutive days when another feasible slot costs the same.
    private func demanding(_ kind: ConcurrentFatigue.SessionKind) -> Bool {
        switch kind {
        case let .run(hard): hard
        case let .strength(legs): legs != .none
        }
    }

    /// Re-evaluate the surrounding key sessions after all proposed moves have been placed.
    func finalizedMoveCosts() -> [WeekReplanner.MoveCost] {
        moveCosts.map { original in
            let run = goal.scheduledRuns.first { $0.id == original.id }
            let lift = goal.scheduledStrength.first { $0.id == original.id }
            let kind: ConcurrentFatigue.SessionKind = if let run {
                .run(hard: ConcurrentFatigue.isHard(run.purpose))
            } else {
                .strength(legs: plannedLegDemand(lift?.routineID))
            }
            let final = moveCost(id: original.id, target: original.target, priority: original.priority, kind: kind)
            return .init(id: original.id, target: original.target, priority: original.priority,
                         displaced: original.displaced, nextKeyDay: final.nextKeyDay,
                         nextKeyImpact: final.nextKeyImpact, nextKeyAdjacent: final.nextKeyAdjacent,
                         previousKeyAdjacent: final.previousKeyAdjacent)
        }
    }

    private mutating func best(_ costs: [WeekReplanner.MoveCost]) -> CalendarDay? {
        guard let winner = costs.min(by: {
            let left = rank($0), right = rank($1)
            return left == right ? $0.target < $1.target : left.lexicographicallyPrecedes(right)
        }) else { return nil }
        let tied = costs.filter { rank($0) == rank(winner) }
        if tied.count > 1 {
            for cost in tied.sorted(by: { $0.target < $1.target }) {
                pairingContexts += matchingHistory(for: cost)
            }
        }
        return winner.target
    }

    /// A planned day has no session order or hour gap. Match the observable exercise, run type and leg demand
    /// and retain each historical group's own order and interval as context only.
    private func matchingHistory(for cost: WeekReplanner.MoveCost) -> [WeekReplanner.PairingContext] {
        let run = goal.scheduledRuns.first { $0.id == cost.id }
            ?? pendingRuns(goal.scheduledRuns).first { $0.day == cost.target }
        let lift = goal.scheduledStrength.first { $0.id == cost.id }
            ?? pendingStrength().first { $0.day == cost.target }
        guard let run, let lift,
              let routine = inputs.routines.first(where: { $0.id == lift.routineID }) else { return [] }
        let demand = plannedLegDemand(lift.routineID)
        let type: RunLiftPairingComparison.RunType = ConcurrentFatigue.isHard(run.purpose) ? .hard : .easy
        return inputs.pairingHistory.compactMap { result in
            let kind = result.group.kind
            guard result.pairs > 0, result.group.sameDay, kind.runType == type, kind.legDemand == demand,
                  case let .lift(exercise) = kind.outcome, routine.exerciseIDs.contains(exercise) else { return nil }
            return .init(id: cost.id, target: cost.target, group: result.group, pairs: result.pairs,
                         pattern: result.pattern, repeatedlyTolerated: result.isRepeatedlyTolerated)
        }
    }

    mutating func moveTarget(for run: PlannedRun, earliest: CalendarDay) -> CalendarDay? {
        let first = max(earliest, day(2, from: run.day))
        let last = day(7, from: run.day)
        guard first <= last else { return nil }
        var costs: [WeekReplanner.MoveCost] = []
        var current = first
        while current <= last {
            defer { current = day(1, from: current) }
            guard !inputs.unavailableDays.contains(current), clearOfRaces(current, run: run),
                  !inputs.recordedRuns.contains(where: {
                      CalendarDay($0.startedAt, calendar: calendar) == current
                  }) else { continue }
            var candidate = goal
            candidate.setRunningSchedule(goal.scheduledRuns.filter {
                !($0.day == current && WeekReplanner.priority(of: $0, goal: goal) < .key && $0.completion == nil)
            })
            candidate.setStrengthSchedule([])
            let kind = ConcurrentFatigue.SessionKind.run(hard: ConcurrentFatigue.isHard(run.purpose))
            guard EasyRunAdvisor.canReschedule(run, to: current, goal: candidate, calendar: calendar),
                  ConcurrentFatigue.compatibility(
                      of: .init(day: current, kind: kind),
                      with: fatigueSessions(excluding: run.id, runs: candidate.scheduledRuns), calendar: calendar
                  ).verdict == .compatible else { continue }
            costs.append(moveCost(id: run.id, target: current, priority: WeekReplanner.priority(of: run, goal: goal),
                                  kind: kind))
        }
        return best(costs)
    }

    mutating func strengthTarget(for entry: PlannedStrength) -> CalendarDay? {
        let last = day(settings.missedLookbackDays, from: entry.day)
        var costs: [WeekReplanner.MoveCost] = []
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
            let kind = ConcurrentFatigue.SessionKind.strength(legs: plannedLegDemand(entry.routineID))
            guard ConcurrentFatigue.compatibility(
                of: .init(day: current, kind: kind),
                with: fatigueSessions(excluding: entry.id, runs: goal.scheduledRuns), calendar: calendar
            ).verdict == .compatible else { continue }
            // Strength moves cannot displace a run. A same-day run is already rejected for leg work.
            var cost = moveCost(id: entry.id, target: current,
                                priority: WeekReplanner.priority(of: entry, goal: goal), kind: kind)
            cost = .init(id: cost.id, target: cost.target, priority: cost.priority, displaced: [],
                         nextKeyDay: cost.nextKeyDay, nextKeyImpact: cost.nextKeyImpact,
                         nextKeyAdjacent: cost.nextKeyAdjacent, previousKeyAdjacent: cost.previousKeyAdjacent)
            costs.append(cost)
        }
        return best(costs)
    }
}
