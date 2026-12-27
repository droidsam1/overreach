import Analytics
import Domain
import Foundation

struct PlanEvaluationHistory {
    let value: PlanEvaluation.RunningHistory?
    let runs: [RunActivity]?

    init(_ snapshot: PlanEvaluationSnapshot) {
        let calendar = snapshot.calendar
        let today = snapshot.today
        let cutoff = today.startDate(in: calendar)
        let actual = snapshot.runs.map { RunDeduplication.removingDuplicates($0.filter { $0.startedAt < cutoff }) }
        runs = actual
        let from = today.adding(days: -28, calendar: calendar)
        let dated = (actual ?? []).map { ($0, CalendarDay($0.startedAt, calendar: calendar)) }
        let recent = dated.filter { $0.1 >= from }.map(\.0)
        let completions = snapshot.profile?.goal?.scheduledRuns.compactMap(\.completion) ?? []
        let stretches = recent.compactMap { Self.knownStretch($0, outcomes: completions) }
            .filter { $0.isFinite && $0 > 0 }
        let weeks = (0..<4).map { offset in
            let start = from.adding(days: offset * 7, calendar: calendar)
            let end = start.adding(days: 7, calendar: calendar)
            let week = dated.filter { $0.1 >= start && $0.1 < end }.map(\.0)
            return PlanEvaluation.ActualRunWeek(
                start: start, dose: Self.dose(week, distance: \.distanceMeters, duration: \.durationSeconds)
            )
        }
        let unmatched = recent.filter { run in !completions.contains { $0.matches(run) } }.count
        value = actual.map { _ in
            .init(from: from, toExclusive: today, weeks: weeks, longestKnownContinuousMeters: stretches.max(),
                  activitiesWithKnownContinuity: stretches.count, unmatchedActivities: unmatched)
        }
    }

    static func knownStretch(_ run: RunActivity, outcomes: [PlannedRunCompletion]) -> Double? {
        if let splits = run.runWalk {
            guard let running = splits.running, running.segments > 0 else { return nil }
            if let longest = running.longestSegmentMeters { return longest }
            return running.segments == 1 ? running.distanceMeters : nil
        }
        return RunWalkProgression.knownStretch(run, outcomes: outcomes)
    }

    func planned(_ runs: [PlannedRun]) -> PlanEvaluation.RunDose {
        Self.dose(runs, distance: { $0.distanceMeters.map(Double.init) },
                  duration: { $0.durationMinutes.map { Double($0) * 60 } })
    }

    func plannedWeeks(_ runs: [PlannedRun], snapshot: PlanEvaluationSnapshot) -> [PlanEvaluation.PlannedRunWeek] {
        let calendar = snapshot.calendar
        let start = snapshot.today.startDate(in: calendar)
        let grouped = Dictionary(grouping: runs) { run in
            let days = calendar.dateComponents([.day], from: start, to: run.day.startDate(in: calendar)).day ?? 0
            return snapshot.today.adding(days: 7 * (days / 7), calendar: calendar)
        }
        let observed = value?.weeks.map(\.dose) ?? []
        let actualCount = observed.reduce(0) { $0 + $1.count }
        let averageDistance = observed.reduce(0) { $0 + $1.knownDistanceMeters } / 4
        let averageDuration = observed.reduce(0) { $0 + $1.knownDurationSeconds } / 4
        let completeDistances = observed.reduce(0) { $0 + $1.distancesKnown } == actualCount
        let completeDurations = observed.reduce(0) { $0 + $1.durationsKnown } == actualCount
        return grouped.keys.sorted().map { day in
            let week = grouped[day, default: []]
            let required = planned(week.filter { !$0.isOptional })
            let optional = planned(week.filter(\.isOptional))
            let distance = completeDistances && required.distancesKnown == required.count && averageDistance > 0
                ? required.knownDistanceMeters / averageDistance : nil
            let duration = completeDurations && required.durationsKnown == required.count && averageDuration > 0
                ? required.knownDurationSeconds / averageDuration : nil
            return .init(start: day, required: required, optional: optional,
                         requiredDistanceRatioToObservedWeek: distance, requiredDurationRatioToObservedWeek: duration)
        }
    }

    private static func dose<T>(
        _ items: [T], distance: (T) -> Double?, duration: (T) -> Double?
    ) -> PlanEvaluation.RunDose {
        let distances = items.compactMap(distance).filter { $0.isFinite && $0 > 0 }
        let durations = items.compactMap(duration).filter { $0.isFinite && $0 > 0 }
        return .init(count: items.count, knownDistanceMeters: distances.reduce(0, +),
                     knownDurationSeconds: durations.reduce(0, +), distancesKnown: distances.count,
                     durationsKnown: durations.count)
    }
}

extension PlanProjection {
    var constraints: [PlanEvaluation.Diagnostic] {
        let availability = snapshot.availability.keys.sorted().flatMap(availabilityWarnings)
        let clashes = Dictionary(grouping: pendingRuns, by: \.day)
        let conflicts = clashes.keys.sorted().compactMap { day -> PlanEvaluation.Diagnostic? in
            let required = clashes[day, default: []].filter { !$0.isOptional }
            let rest = schedule.contains { $0.day == day && $0.purpose == .rest }
            guard required.count > 1 || rest else { return nil }
            return .init("runDayClash", "schedule[\(day)]",
                         "Move an active run so the day has one run or the declared rest.")
        }
        return availability + conflicts
    }

    private func availabilityWarnings(_ day: CalendarDay) -> [PlanEvaluation.Diagnostic] {
        guard let limit = snapshot.availability[day] else { return [] }
        let end = day.adding(days: 7, calendar: snapshot.calendar)
        let required = pendingRuns.count { !$0.isOptional && $0.day >= day && $0.day < end }
        let block = PlanSchedule.runningBlock(blocks, today: day, calendar: snapshot.calendar)
        var result: [PlanEvaluation.Diagnostic] = []
        if required > limit.runSlots {
            result.append(.init("runAvailability", "availability[\(day)].runSlots",
                                "Fit \(required) required runs into \(limit.runSlots) slots or make extras optional."))
        }
        if let block, block.requiredSessionsPerWeek > limit.strengthSlots {
            let correction = "Fit \(block.requiredSessionsPerWeek) required sessions into \(limit.strengthSlots) slots."
            result.append(.init("strengthAvailability", "availability[\(day)].strengthSlots", correction))
        }
        return result
    }
}
