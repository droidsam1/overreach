import Domain
import Foundation

extension WeekReplanner {
    /// A day of the proposed week with both a planned run and planned strength.
    public struct PlannedPairing: Hashable, Sendable {
        public let day: CalendarDay
        public let runID: UUID
        public let strengthID: UUID
        /// Planned sessions have no times, so their order and gap stay unknown.
        public let pairing: ConcurrentFatigue.Pairing
    }
}

extension WeekReplanPlan {
    /// Judged on the schedule after the changes. A race, pain or illness constraint takes the place of the
    /// long-term part; nothing here moves a session.
    func plannedPairings() -> [WeekReplanner.PlannedPairing] {
        let runs = goal.scheduledRuns.filter {
            $0.day >= today && !$0.isPostponed && $0.completion == nil && $0.purpose != .rest
        }
        return goal.scheduledStrength.filter { $0.day >= today }.flatMap { entry in
            let ids = inputs.routines.first { $0.id == entry.routineID }?.exerciseIDs ?? []
            let qualities = ConcurrentFatigue.lowerBodyQualities(of: ids, exercises: inputs.exercises, goal: goal)
            let legs = plannedLegDemand(entry.routineID)
            let lift = ConcurrentFatigue.Session(day: entry.day, kind: .strength(legs: legs))
            return runs.filter { $0.day == entry.day }.map { run in
                let session = ConcurrentFatigue.Session(
                    day: run.day, kind: .run(hard: ConcurrentFatigue.isHard(run.purpose))
                )
                return WeekReplanner.PlannedPairing(
                    day: entry.day, runID: run.id, strengthID: entry.id,
                    pairing: ConcurrentFatigue.pairing(
                        run: session, lift: lift, qualities: qualities, constraint: constraint(on: entry.day),
                        calendar: calendar
                    )
                )
            }
        }
    }

    /// A race that day or the next, a recent illness, or a run in the last week whose pain was not tolerated.
    func constraint(on day: CalendarDay) -> ConcurrentFatigue.Constraint? {
        if races.contains(day) || races.contains(self.day(1, from: day)) { return .race }
        if lastSickDay != nil { return .illness }
        let reports = goal.scheduledRuns.compactMap { $0.completion?.painReport } + goal.runPainReports
        let recent = reports.contains { report in
            CalendarDay(report.startedAt, calendar: calendar) >= self.day(-7)
                && report.reportsPain && !report.isTolerated()
        }
        return recent ? .pain : nil
    }
}
