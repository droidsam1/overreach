import Domain
import Foundation

// MARK: - Goal and planned runs of `overreach.plan` v2 (ADR-0054)

extension PlanImport {
    /// The goal fields a plan sets. Applied over the stored goal at confirmation, so its schedules and pain
    /// answers stay.
    public struct GoalChange: Hashable, Sendable {
        public let kind: TrainingGoal.Kind
        public let priority: DisciplinePriority?
        public let targetDate: CalendarDay?
        public let priorityLifts: [UUID]?
        public let running: RunningGoal?
        /// The athlete already had a goal.
        public let isUpdate: Bool
    }

    public enum RunAction: Hashable, Sendable { case add, update, remove }

    public struct RunChange: Hashable, Sendable {
        public let run: PlannedRun
        public let action: RunAction
    }

    /// The goal after the import: the stored one with the plan's goal fields, and its planned runs added, updated,
    /// replaced or removed. `nil` when there was no goal and the plan sets none.
    public func applying(to stored: TrainingGoal?) -> TrainingGoal? {
        let result = updatedGoal(over: stored) ?? stored
        guard var updated = result, !runs.isEmpty else { return result }
        updated.setRunningSchedule(applyingRuns(to: updated.scheduledRuns))
        return updated
    }

    private func updatedGoal(over stored: TrainingGoal?) -> TrainingGoal? {
        guard let change = goal else { return nil }
        var updated = stored ?? TrainingGoal(kind: change.kind)
        updated.kind = change.kind
        if let priority = change.priority { updated.priority = priority }
        if let targetDate = change.targetDate { updated.targetDate = targetDate }
        if let lifts = change.priorityLifts { updated.priorityLifts = lifts }
        if let running = change.running { updated.running = running }
        return updated
    }

    /// Planned runs after the import. In replace mode, entries from the first planned run on that are not completed
    /// give way to the plan's.
    public func applyingRuns(to existing: [PlannedRun]) -> [PlannedRun] {
        let touched = Set(runs.map(\.run.id))
        var kept = existing.filter { !touched.contains($0.id) }
        if let from = runsReplacedFrom {
            kept.removeAll { $0.day >= from && $0.completion == nil }
        }
        let added = runs.filter { $0.action != .remove }.map(\.run)
        return (kept + added).sorted { ($0.day, $0.id.uuidString) < ($1.day, $1.id.uuidString) }
    }
}

/// Which run a proposal is: its path in the reply, the stored run it changes and the id the AI gave.
struct RunKey {
    let field: String
    let matchID: UUID?
    let explicitID: String
}

/// How a plan's runs are placed: weeks count from `planStart`, and no run is before `today`.
struct RunPlacement {
    let planStart: CalendarDay
    let today: CalendarDay
    let calendar: Calendar
}

extension PlanImporter {
    /// The goal and runs of a v2 plan, and the run warnings once they are valid.
    static func hybrid(
        _ message: PlanMessage, profile: AthleteProfile?, lookup: ExerciseLookup, placement: RunPlacement,
        into result: inout PlanImport
    ) {
        let stored = profile?.goal
        if let proposal = message.goal {
            result.goal = goal(proposal, stored: stored, lookup: lookup, issues: &result.issues)
        }
        let proposals = message.runs ?? []
        guard !proposals.isEmpty else { return }
        let kind = result.goal?.kind ?? (message.goal?.kind).flatMap(TrainingGoal.Kind.init(rawValue:)) ?? stored?.kind
        if proposals.contains(where: { $0.remove != true }), kind != .hybrid {
            result.issues.append(.needsHybridGoal(field: "runs"))
        }
        let scheduled = stored?.scheduledRuns ?? []
        result.runs = runs(proposals, stored: scheduled, placement: placement, issues: &result.issues,
                           warnings: &result.warnings)
        if !result.extendsPlan {
            result.runsReplacedFrom = result.runs.filter { $0.action != .remove }.map(\.run.day).min()
        }
        guard result.issues.isEmpty else { return }
        let proposed = Set(result.runs.filter { $0.action != .remove }.map(\.run.id))
        result.warnings += runSpikes(
            in: result.applyingRuns(to: scheduled), proposed: proposed, calendar: placement.calendar
        )
    }

    /// Where an extending plan's blocks start: after the last declared block, if that ends later than `start`.
    static func blockStart(
        _ start: CalendarDay, extending: Bool, after profile: AthleteProfile?, calendar: Calendar
    ) -> CalendarDay {
        let declaredEnd = (profile?.declaredBlocks ?? []).compactMap { $0.end(calendar: calendar) }.max()
        guard extending, let end = declaredEnd, end > start else { return start }
        return end
    }

    static let runningDistanceRange = 100...1_000_000
    static let runningTargetRange = 1...604_800
    static let runDurationRange = 1...1_440
    static let runDistanceRange = 1...1_000_000
    static let runWeekRange = 1...104
    static let repetitionRange = 1...100
    static let recoveryRange = 1...3_600
    /// A planned run longer than this share of the longest run in the 30 days before it is flagged
    /// (`run-walk-progression`, session ceiling).
    static let runCeiling = 1.1
    static let weekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]

    /// The goal fields of the plan, or `nil` when it sets none or any of them is wrong.
    static func goal(
        _ proposal: PlanMessage.GoalProposal, stored: TrainingGoal?, lookup: ExerciseLookup, issues: inout [PlanIssue]
    ) -> PlanImport.GoalChange? {
        let before = issues.count
        var kind = stored?.kind
        if let value = proposal.kind {
            if let parsed = TrainingGoal.Kind(rawValue: value) {
                kind = parsed
            } else {
                issues.append(.invalidValue(field: "goal.kind", value: value,
                                            expected: "strength, hypertrophy, general or hybrid"))
            }
        } else if stored == nil {
            issues.append(.invalidValue(field: "goal.kind", value: "missing", expected: "a kind for a new goal"))
        }
        var priority: DisciplinePriority?
        if let value = proposal.priority {
            priority = DisciplinePriority(rawValue: value)
            if priority == nil {
                issues.append(.invalidValue(field: "goal.priority", value: value,
                                            expected: "balanced, running or strength"))
            }
        }
        var targetDate: CalendarDay?
        if let text = proposal.targetDate {
            targetDate = day(text)
            if targetDate == nil {
                issues.append(.invalidValue(field: "goal.targetDate", value: text, expected: "a date like 2027-01-04"))
            }
        }
        let lifts = proposal.priorityLifts.map { names in names.compactMap { lookup.resolve($0, issues: &issues)?.id } }
        let running = proposal.running.flatMap { runningGoal($0, issues: &issues) }
        if proposal.running != nil || priority != nil, let kind, kind != .hybrid {
            issues.append(.needsHybridGoal(field: proposal.running != nil ? "goal.running" : "goal.priority"))
        }
        guard issues.count == before, let kind else { return nil }
        return .init(kind: kind, priority: priority, targetDate: targetDate, priorityLifts: lifts, running: running,
                     isUpdate: stored != nil)
    }

    private static func runningGoal(
        _ proposal: PlanMessage.RunningGoalProposal, issues: inout [PlanIssue]
    ) -> RunningGoal? {
        let before = issues.count
        let distance = proposal.distanceMeters ?? 0
        if !runningDistanceRange.contains(distance) {
            issues.append(.invalidValue(field: "goal.running.distanceMeters",
                                        value: proposal.distanceMeters.map(String.init) ?? "missing",
                                        expected: "100 to 1000000"))
        }
        if let target = proposal.targetSeconds, !runningTargetRange.contains(target) {
            issues.append(.invalidValue(field: "goal.running.targetSeconds", value: "\(target)",
                                        expected: "1 to 604800"))
        }
        guard issues.count == before else { return nil }
        return RunningGoal(distanceMeters: distance, targetSeconds: proposal.targetSeconds,
                           aimsForPainFree: proposal.aimsForPainFree ?? false)
    }

    /// The plan's runs against the stored ones. Weeks count from `planStart`.
    static func runs(
        _ proposals: [PlanMessage.RunProposal], stored: [PlannedRun], placement: RunPlacement,
        issues: inout [PlanIssue], warnings: inout [PlanWarning]
    ) -> [PlanImport.RunChange] {
        var result: [PlanImport.RunChange] = []
        var ids = Set<UUID>()
        for (index, proposal) in proposals.enumerated() {
            let field = "runs[\(index)]"
            let explicitID = proposal.id?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let match = explicitID.isEmpty ? nil : stored.first {
                $0.id == UUID(uuidString: explicitID) || $0.id == UUID.stable("ai-run|\(explicitID)")
            }
            if match?.completion != nil {
                issues.append(.completedRun(field: field))
                continue
            }
            if proposal.remove == true {
                guard let match else {
                    issues.append(.unknownRun(id: explicitID.isEmpty ? "missing" : explicitID))
                    continue
                }
                if ids.insert(match.id).inserted {
                    result.append(.init(run: match, action: .remove))
                } else {
                    issues.append(.duplicateRun(id: explicitID))
                }
                continue
            }
            let key = RunKey(field: field, matchID: match?.id, explicitID: explicitID)
            guard let run = run(proposal, key: key, placement: placement, issues: &issues, warnings: &warnings) else {
                continue
            }
            guard ids.insert(run.id).inserted else {
                issues.append(.duplicateRun(id: explicitID.isEmpty ? "\(run.day) \(run.purpose.rawValue)" : explicitID))
                continue
            }
            result.append(.init(run: run, action: match == nil ? .add : .update))
        }
        return result
    }

    private static func run(
        _ proposal: PlanMessage.RunProposal, key: RunKey,
        placement: RunPlacement, issues: inout [PlanIssue], warnings: inout [PlanWarning]
    ) -> PlannedRun? {
        let field = key.field
        let before = issues.count
        let purpose = proposal.purpose.flatMap(PlannedRun.Purpose.init(rawValue:))
        if purpose == nil {
            issues.append(.invalidValue(field: "\(field).purpose", value: proposal.purpose ?? "missing",
                                        expected: "easy, intervals, tempo, threshold, long, race or rest"))
        }
        let day = runDay(proposal, field: field, placement: placement, issues: &issues)
        if let day, day < placement.today {
            issues.append(.invalidValue(field: "\(field).day", value: day.description, expected: "today or later"))
        }
        check(proposal.durationMinutes, runDurationRange, "\(field).durationMinutes", &issues)
        check(proposal.distanceMeters, runDistanceRange, "\(field).distanceMeters", &issues)
        let prescription = proposal.prescription.flatMap {
            runPrescription($0, field: "\(field).prescription", issues: &issues)
        }
        var priority: PlannedRun.RacePriority?
        if let value = proposal.racePriority {
            priority = PlannedRun.RacePriority(rawValue: value)
            if priority == nil {
                issues.append(.invalidValue(field: "\(field).racePriority", value: value,
                                            expected: "primary or secondary"))
            } else if purpose != .race {
                warnings.append(.ignoredField("\(field).racePriority"))
            }
        }
        if purpose == .rest {
            let unused = [("durationMinutes", proposal.durationMinutes != nil),
                          ("distanceMeters", proposal.distanceMeters != nil),
                          ("prescription", proposal.prescription != nil)]
            warnings += unused.filter(\.1).map { .ignoredField("\(field).\($0.0)") }
        }
        guard issues.count == before, let purpose, let day else { return nil }
        let id = key.matchID ?? UUID.stable(
            key.explicitID.isEmpty ? "ai-run|\(day)|\(purpose.rawValue)" : "ai-run|\(key.explicitID)"
        )
        return PlannedRun(id: id, day: day, purpose: purpose, durationMinutes: proposal.durationMinutes,
                          distanceMeters: proposal.distanceMeters, prescription: prescription, racePriority: priority)
    }

    private static func runDay(
        _ proposal: PlanMessage.RunProposal, field: String, placement: RunPlacement, issues: inout [PlanIssue]
    ) -> CalendarDay? {
        let calendar = placement.calendar
        if let text = proposal.day {
            if proposal.week != nil || proposal.weekday != nil {
                issues.append(.invalidValue(field: "\(field).day", value: text,
                                            expected: "either day or week and weekday"))
                return nil
            }
            guard let day = day(text) else {
                issues.append(.invalidValue(field: "\(field).day", value: text, expected: "a date like 2027-01-04"))
                return nil
            }
            return day
        }
        guard let week = proposal.week, runWeekRange.contains(week) else {
            issues.append(.invalidValue(field: "\(field).week", value: proposal.week.map(String.init) ?? "missing",
                                        expected: "1 to 104, or a day"))
            return nil
        }
        guard let weekday = proposal.weekday.flatMap({ weekdays.firstIndex(of: $0.lowercased()) }) else {
            issues.append(.invalidValue(field: "\(field).weekday", value: proposal.weekday ?? "missing",
                                        expected: "monday to sunday"))
            return nil
        }
        let first = placement.planStart.adding(days: (week - 1) * 7, calendar: calendar)
        let firstWeekday = calendar.component(.weekday, from: first.startDate(in: calendar)) - 1
        return first.adding(days: (weekday - firstWeekday + 7) % 7, calendar: calendar)
    }

    private static func runPrescription(
        _ proposal: PlanMessage.RunPrescriptionProposal, field: String, issues: inout [PlanIssue]
    ) -> PlannedRun.Prescription? {
        let before = issues.count
        check(proposal.repetitions, repetitionRange, "\(field).repetitions", &issues)
        check(proposal.recoverySeconds, recoveryRange, "\(field).recoverySeconds", &issues)
        var basis: PlannedRun.IntensityBasis?
        if let value = proposal.intensityBasis {
            basis = PlannedRun.IntensityBasis(rawValue: value)
            if basis == nil {
                issues.append(.invalidValue(field: "\(field).intensityBasis", value: value,
                                            expected: "pace, heartRateZone or perceivedEffort"))
            }
        }
        if let target = proposal.intensityTarget {
            let range = basis == .pace ? 1...86_400 : 1...10
            if !range.contains(target) {
                issues.append(.invalidValue(field: "\(field).intensityTarget", value: "\(target)",
                                            expected: "\(range.lowerBound) to \(range.upperBound)"))
            }
        }
        guard issues.count == before else { return nil }
        return PlannedRun.Prescription(repetitions: proposal.repetitions, recoverySeconds: proposal.recoverySeconds,
                                       intensityBasis: basis, intensityTarget: proposal.intensityTarget)
    }

    private static func check(_ value: Int?, _ range: ClosedRange<Int>, _ field: String, _ issues: inout [PlanIssue]) {
        guard let value, !range.contains(value) else { return }
        issues.append(.invalidValue(field: field, value: "\(value)",
                                    expected: "\(range.lowerBound) to \(range.upperBound)"))
    }

    /// Planned runs more than 10% longer, in distance or time, than the longest run of the 30 days before them,
    /// counting completed runs and the runs planned after the import (`run-walk-progression`).
    static func runSpikes(in schedule: [PlannedRun], proposed: Set<UUID>, calendar: Calendar) -> [PlanWarning] {
        let metrics: [(PlannedRun) -> Double?] = [
            { $0.completion?.distanceMeters ?? $0.distanceMeters.map(Double.init) },
            { $0.completion.map { $0.durationSeconds / 60 } ?? $0.durationMinutes.map(Double.init) },
        ]
        var warnings: [PlanWarning] = []
        for run in schedule.sorted(by: { $0.day < $1.day }) where proposed.contains(run.id) && run.purpose != .race {
            let window = run.day.adding(days: -30, calendar: calendar)
            let earlier = schedule.filter { $0.day >= window && $0.day < run.day && $0.purpose != .rest }
            for (isDistance, metric) in zip([true, false], metrics) {
                guard let value = metric(run), let longest = earlier.compactMap(metric).max(), longest > 0,
                      value > longest * runCeiling else { continue }
                warnings.append(.runLongerThanRecent(day: run.day, value: Int(value.rounded()),
                                                     longest: Int(longest.rounded()), isDistance: isDistance))
                break
            }
        }
        return warnings
    }
}
