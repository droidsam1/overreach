import Analytics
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
        let kept = existing.filter { !touched.contains($0.id) }
        let added = runs.filter { $0.action != .remove }.map(\.run)
        return (kept + added).sorted { ($0.day, $0.id.uuidString) < ($1.day, $1.id.uuidString) }
    }
}

/// Which run a proposal is: its path in the reply, the stored run it changes and the id the AI gave.
struct RunKey {
    let field: String
    let matchID: UUID?
    let explicitID: String
    /// The day the app placed a run session on; plan runs give theirs.
    var day: CalendarDay?
}

/// How a plan's runs are placed: weeks count from `planStart`, and no run is before `today`.
struct RunPlacement {
    let planStart: CalendarDay
    let today: CalendarDay
    let calendar: Calendar
    /// Recorded runs of the last 30 days or more, for the single-session ceiling.
    var recentRuns: [RunActivity] = []
    /// Days of dated lower-body strength, which run sessions can ask to avoid the day after.
    var lowerBodyDays: Set<CalendarDay> = []
}

extension PlanImporter {
    /// The goal and runs of a v2 plan, and the run warnings once they are valid.
    static func hybrid(
        _ message: PlanMessage, profile: AthleteProfile?, lookup: ExerciseLookup, placement: RunPlacement,
        into result: inout PlanImport
    ) {
        let sessions = result.runSessions
        let stored = profile?.goal
        if let proposal = message.goal {
            result.goal = goal(proposal, stored: stored, lookup: lookup, issues: &result.issues)
        }
        let proposals = message.runs ?? []
        let scheduled = stored?.scheduledRuns ?? []
        guard !proposals.isEmpty || !sessions.isEmpty else {
            result.runs = droppedSessionRuns(stored: scheduled, declared: profile?.declaredBlocks ?? [],
                                             planned: result, today: placement.today)
            return
        }
        let kind = result.goal?.kind ?? (message.goal?.kind).flatMap(TrainingGoal.Kind.init(rawValue:)) ?? stored?.kind
        if proposals.contains(where: { $0.remove != true }), kind != .hybrid {
            result.issues.append(.needsHybridGoal(field: "runs"))
        }
        if let first = sessions.first, kind != .hybrid {
            result.issues.append(.needsHybridGoal(field: "\(first.field).runSessions"))
        }
        let items = proposals.enumerated().map { RunItem(proposal: $1, field: "runs[\($0)]") }
        result.runs = runs(items, stored: scheduled, placement: placement, issues: &result.issues,
                           warnings: &result.warnings)
        let taken = Set(result.runs.filter { $0.action != .remove }.map(\.run.day))
        let placed = sessionRuns(stored: scheduled, taken: taken, placement: placement, into: &result)
        result.runs += runs(placed, stored: scheduled, placement: placement, issues: &result.issues,
                            warnings: &result.warnings)
        result.runs += droppedSessionRuns(stored: scheduled, declared: profile?.declaredBlocks ?? [],
                                          planned: result, today: placement.today)
        if !result.extendsPlan {
            result.runs += replaced(scheduled, by: result.runs)
        }
        guard result.issues.isEmpty else { return }
        let proposed = result.runs.filter { $0.action != .remove }
        let warnings = SessionCeiling.warnings(
            schedule: result.applyingRuns(to: scheduled), runs: placement.recentRuns, today: placement.today,
            calendar: placement.calendar
        )
        result.warnings += proposed.compactMap { change in
            warnings[change.run.id].map { .runOverSessionCeiling(day: change.run.day, ceiling: $0) }
        }
        result.warnings += proposed.compactMap { change in
            hardRunAfterLegs(change.run, placement: placement) == nil
                ? nil : .hardRunAfterLegStrength(day: change.run.day)
        }
    }

    /// A planned hard run the day after dated leg strength (`ConcurrentFatigue`, ADR-0058). The routine's load is
    /// not known before it is done, so the leg day counts as moderate: a caution, never a block.
    static func hardRunAfterLegs(_ run: PlannedRun, placement: RunPlacement) -> ConcurrentFatigue.Answer? {
        guard ConcurrentFatigue.isHard(run.purpose), run.completion == nil, !run.isPostponed else { return nil }
        let calendar = placement.calendar
        let legs = placement.lowerBodyDays.filter { $0 < run.day }.map {
            ConcurrentFatigue.Session(day: $0, kind: .strength(legs: .moderate))
        }
        let answer = ConcurrentFatigue.compatibility(
            of: .init(day: run.day, kind: .run(hard: true)), with: legs, calendar: calendar
        )
        return answer.verdict == .compatible ? nil : answer
    }

    /// Replace mode: stored runs from the plan's first run on that give way to it. Completed runs stay, and so do
    /// runs the athlete moved or postponed, which only an explicit `remove` takes away.
    private static func replaced(_ stored: [PlannedRun], by changes: [PlanImport.RunChange]) -> [PlanImport.RunChange] {
        guard let from = changes.filter({ $0.action != .remove }).map(\.run.day).min() else { return [] }
        let touched = Set(changes.map(\.run.id))
        return stored.filter {
            $0.day >= from && $0.completion == nil && !$0.isAdjusted && !$0.isPostponed && !touched.contains($0.id)
        }.map { .init(run: $0, action: .remove) }
    }

    /// Places the plan's blocks against the declared ones and checks that no finished block is rewritten. Replace
    /// mode keeps them back to back from the plan's start. Extend mode updates blocks whose key is already declared,
    /// keeping their start, and puts the others after the last declared block.
    static func place(_ result: inout PlanImport, declared: [TrainingBlock], today: CalendarDay, calendar: Calendar) {
        guard let first = result.blocks.first else { return }
        let finished = { (block: TrainingBlock) in block.end(calendar: calendar).map { $0 <= today } ?? false }
        guard result.extendsPlan else {
            let removed = declared.filter { $0.isDeclared && $0.start >= first.start }
            if let past = removed.first(where: finished) {
                result.issues.append(.rewritesPastBlock(name: past.name ?? past.focus.rawValue))
            }
            return
        }
        let byKey = Dictionary(
            declared.compactMap { block in block.planKey.map { ($0, block) } }, uniquingKeysWith: { first, _ in first }
        )
        var placed: [TrainingBlock] = []
        for var block in result.blocks {
            guard let key = block.planKey, let stored = byKey[key] else { continue }
            if finished(stored) { result.issues.append(.rewritesPastBlock(name: stored.name ?? key)) }
            block.start = stored.start
            block.extendedWeeks = stored.extendedWeeks
            block.specializedMuscles = stored.specializedMuscles
            result.updatedBlockKeys.insert(key)
            placed.append(block)
        }
        let updated = declared.map { block in
            block.planKey.flatMap { key in placed.first { $0.planKey == key } } ?? block
        }
        var cursor = ([first.start] + updated.compactMap { $0.end(calendar: calendar) }).max() ?? first.start
        result.blocks = result.blocks.map { block in
            if let key = block.planKey, let update = placed.first(where: { $0.planKey == key }) { return update }
            var block = block
            block.start = cursor
            cursor = cursor.adding(days: (block.plannedWeeks ?? 0) * 7, calendar: calendar)
            return block
        }
        let all = result.applying(to: declared).filter(\.isDeclared).sorted { $0.start < $1.start }
        for (earlier, later) in zip(all, all.dropFirst()) {
            if let end = earlier.end(calendar: calendar), end > later.start {
                result.issues.append(.overlappingBlocks(first: earlier.name ?? earlier.focus.rawValue,
                                                        second: later.name ?? later.focus.rawValue))
            }
        }
    }

    static let runningDistanceRange = 100...1_000_000
    static let runningTargetRange = 1...604_800
    static let runDurationRange = 1...1_440
    static let runDistanceRange = 1...1_000_000
    static let runWeekRange = 1...104
    static let repetitionRange = 1...100
    static let recoveryRange = 1...3_600
    static let phaseRange = 1...120
    static let intervalMetersRange = 1...100_000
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
                           aimsForPainFree: proposal.aimsForPainFree ?? false,
                           requiresContinuousRunning: proposal.continuous ?? false)
    }

    /// The plan's runs against the stored ones. Weeks count from `planStart`.
    static func runs(
        _ items: [RunItem], stored: [PlannedRun], placement: RunPlacement,
        issues: inout [PlanIssue], warnings: inout [PlanWarning]
    ) -> [PlanImport.RunChange] {
        var result: [PlanImport.RunChange] = []
        var ids = Set<UUID>()
        for item in items {
            let proposal = item.proposal
            let field = item.field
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
            let key = RunKey(field: field, matchID: match?.id, explicitID: explicitID, day: item.day)
            guard let run = run(proposal, key: key, placement: placement, issues: &issues, warnings: &warnings) else {
                continue
            }
            // A run without an id is the same entry when it has the same day and purpose.
            let existing = stored.first { $0.id == run.id }
            if existing?.completion != nil {
                issues.append(.completedRun(field: field))
                continue
            }
            guard ids.insert(run.id).inserted else {
                issues.append(.duplicateRun(id: explicitID.isEmpty ? "\(run.day) \(run.purpose.rawValue)" : explicitID))
                continue
            }
            result.append(.init(run: run, action: existing == nil ? .add : .update))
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
        let day = key.day ?? runDay(proposal, field: field, placement: placement, issues: &issues)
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
        if proposal.required == false, purpose == .rest || purpose == .race {
            warnings.append(.ignoredField("\(field).required"))
        }
        guard issues.count == before, let purpose, let day else { return nil }
        let id = key.matchID ?? UUID.stable(
            key.explicitID.isEmpty ? "ai-run|\(day)|\(purpose.rawValue)" : "ai-run|\(key.explicitID)"
        )
        warnings += structureWarnings(prescription, day: day, minutes: proposal.durationMinutes,
                                      meters: proposal.distanceMeters)
        return PlannedRun(id: id, day: day, purpose: purpose, durationMinutes: proposal.durationMinutes,
                          distanceMeters: proposal.distanceMeters, prescription: prescription, racePriority: priority,
                          isOptional: proposal.required == false)
    }

    /// Minutes of a fully timed structure may pass the duration by this much (rounding of the parts).
    static let structureToleranceMinutes = 2
    static let structureToleranceMeters = 200

    /// Minutes of warm-up, repetitions with their recovery and cool-down, when every part is timed.
    static func structureMinutes(_ prescription: PlanMessage.RunPrescriptionProposal) -> Int? {
        guard let repetitions = prescription.repetitions, let work = prescription.workSeconds,
              prescription.workMeters == nil, prescription.recoveryMeters == nil else { return nil }
        let seconds = repetitions * (work + (prescription.recoverySeconds ?? 0))
            + (prescription.warmUpMinutes ?? 0) * 60 + (prescription.coolDownMinutes ?? 0) * 60
        return Int((Double(seconds) / 60).rounded())
    }

    /// Warm-up, repetitions and cool-down against the run's total, only when every part has the same unit.
    private static func structureWarnings(
        _ prescription: PlannedRun.Prescription?, day: CalendarDay, minutes: Int?, meters: Int?
    ) -> [PlanWarning] {
        guard let prescription, let repetitions = prescription.repetitions, repetitions > 0 else { return [] }
        var result: [PlanWarning] = []
        let proposal = PlanMessage.RunPrescriptionProposal(
            repetitions: repetitions, recoverySeconds: prescription.recoverySeconds,
            warmUpMinutes: prescription.warmUpMinutes, coolDownMinutes: prescription.coolDownMinutes,
            workSeconds: prescription.workSeconds, workMeters: prescription.workMeters,
            recoveryMeters: prescription.recoveryMeters
        )
        if let minutes, let total = structureMinutes(proposal), total > minutes + structureToleranceMinutes {
            result.append(.runStructureOverDuration(day: day, structureMinutes: total, durationMinutes: minutes))
        }
        if let meters, let work = prescription.workMeters, prescription.workSeconds == nil,
           prescription.recoverySeconds == nil, prescription.warmUpMinutes == nil,
           prescription.coolDownMinutes == nil {
            let total = repetitions * (work + (prescription.recoveryMeters ?? 0))
            if total > meters + structureToleranceMeters {
                result.append(.runStructureOverDistance(day: day, structureMeters: total, distanceMeters: meters))
            }
        }
        return result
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

    static func runPrescription(
        _ proposal: PlanMessage.RunPrescriptionProposal, field: String, issues: inout [PlanIssue]
    ) -> PlannedRun.Prescription? {
        let before = issues.count
        check(proposal.repetitions, repetitionRange, "\(field).repetitions", &issues)
        check(proposal.recoverySeconds, recoveryRange, "\(field).recoverySeconds", &issues)
        let structure = runStructure(proposal, field: field, issues: &issues)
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
                                       intensityBasis: basis, intensityTarget: proposal.intensityTarget,
                                       structure: structure)
    }

    /// Warm-up, cool-down and interval lengths. Interval fields need `repetitions`.
    private static func runStructure(
        _ proposal: PlanMessage.RunPrescriptionProposal, field: String, issues: inout [PlanIssue]
    ) -> PlannedRun.Structure? {
        check(proposal.warmUpMinutes, phaseRange, "\(field).warmUpMinutes", &issues)
        check(proposal.coolDownMinutes, phaseRange, "\(field).coolDownMinutes", &issues)
        check(proposal.workSeconds, recoveryRange, "\(field).workSeconds", &issues)
        check(proposal.workMeters, intervalMetersRange, "\(field).workMeters", &issues)
        check(proposal.recoveryMeters, intervalMetersRange, "\(field).recoveryMeters", &issues)
        var recovery: PlannedRun.Recovery?
        if let value = proposal.recovery {
            recovery = PlannedRun.Recovery(rawValue: value)
            if recovery == nil {
                issues.append(.invalidValue(field: "\(field).recovery", value: value, expected: "walk, jog or stand"))
            }
        }
        if proposal.workSeconds != nil, proposal.workMeters != nil {
            issues.append(.invalidValue(field: "\(field).workMeters", value: "\(proposal.workMeters ?? 0)",
                                        expected: "workSeconds or workMeters, not both"))
        }
        let intervals = [proposal.workSeconds, proposal.workMeters, proposal.recoveryMeters].contains { $0 != nil }
            || recovery != nil
        if intervals, proposal.repetitions == nil {
            issues.append(.invalidValue(field: "\(field).repetitions", value: "missing",
                                        expected: "repetitions, for the interval lengths"))
        }
        let structure = PlannedRun.Structure(
            warmUpMinutes: proposal.warmUpMinutes, coolDownMinutes: proposal.coolDownMinutes,
            workSeconds: proposal.workSeconds, workMeters: proposal.workMeters,
            recoveryMeters: proposal.recoveryMeters, recovery: recovery
        )
        return structure == PlannedRun.Structure() ? nil : structure
    }

    static func check(_ value: Int?, _ range: ClosedRange<Int>, _ field: String, _ issues: inout [PlanIssue]) {
        guard let value, !range.contains(value) else { return }
        issues.append(.invalidValue(field: field, value: "\(value)",
                                    expected: "\(range.lowerBound) to \(range.upperBound)"))
    }
}
