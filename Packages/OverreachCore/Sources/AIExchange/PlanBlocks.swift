import Analytics
import Domain
import Foundation

// MARK: - Blocks, routine kinds and holds of `overreach.plan` (issue #34, ADR-0019, ADR-0054)

/// The run sessions of one block, placed once the block's dates are known.
struct BlockRunSessions: Hashable {
    let blockKey: String
    /// The block's path in the reply, e.g. `blocks[1]`.
    let field: String
    let sessions: [PlanMessage.RunSessionProposal]
}

/// One run of the reply to check: an entry of `runs`, or a week of a block's run session already placed on `day`.
struct RunItem {
    let proposal: PlanMessage.RunProposal
    let field: String
    var day: CalendarDay?
}

extension PlanImporter {
    static let sessionsPerWeekRangeV2 = 0...14
    static let multiplierRange = 0.25...2.0
    static let rpeOffsetRange = -3.0...2.0
    static let holdSetRange = 1...10
    static let holdSecondsRange = 1...600
    static let sessionPurposes: Set<PlannedRun.Purpose> = [.easy, .intervals, .tempo, .threshold, .long]

    /// Blocks one after another from `start`. v2 blocks also give a frequency range, optional routines, week
    /// adjustments and run sessions; the run sessions are collected in `sessions` for `hybrid`.
    static func blocks(
        _ message: PlanMessage, from start: CalendarDay, routines: RoutineIndex, exercises: ExerciseLookup,
        calendar: Calendar,
        into planned: inout PlanImport
    ) {
        let isV2 = message.version >= 2
        var start = start
        var keys = Set<String>()
        for (index, proposal) in (message.blocks ?? []).enumerated() {
            let field = "blocks[\(index)]"
            let before = planned.issues.count
            var issues: [PlanIssue] = []
            let focus = self.focus(proposal.focus, field: "\(field).focus", issues: &issues)
            if proposal.focus == nil {
                issues.append(.invalidValue(field: "\(field).focus", value: "missing", expected: focusValues))
            }
            let weeks = proposal.weeks ?? 0
            if !weekRange.contains(weeks) {
                let value = proposal.weeks.map(String.init) ?? "missing"
                issues.append(.invalidValue(field: "\(field).weeks", value: value, expected: "1 to 52"))
            }
            let routineIDs = (proposal.routines ?? []).compactMap { routines.id(for: $0, issues: &issues) }
            let name = proposal.name?.trimmingCharacters(in: .whitespacesAndNewlines)
            var block = TrainingBlock(
                focus: focus ?? .mixed, start: start, plannedWeeks: weeks, isDeclared: true,
                name: name?.isEmpty == false ? name : nil, routineIDs: routineIDs,
                sessionsPerWeek: proposal.sessionsPerWeek
            )
            planned.issues += issues
            if isV2 {
                extras(proposal, field: field, routines: routines, exercises: exercises, block: &block, into: &planned)
                if let key = block.planKey, !keys.insert(key).inserted {
                    planned.issues.append(.invalidValue(field: "\(field).id", value: key,
                                                        expected: "a unique block id"))
                }
            } else if let perWeek = proposal.sessionsPerWeek, !sessionsPerWeekRange.contains(perWeek) {
                planned.issues.append(.invalidValue(field: "\(field).sessionsPerWeek", value: "\(perWeek)",
                                                    expected: "1 to 14"))
            }
            guard planned.issues.count == before, focus != nil else { continue }
            planned.blocks.append(block)
            start = start.adding(days: weeks * 7, calendar: calendar)
        }
    }

    private static func extras(
        _ proposal: PlanMessage.BlockProposal, field: String, routines: RoutineIndex, exercises: ExerciseLookup,
        block: inout TrainingBlock, into planned: inout PlanImport
    ) {
        var issues: [PlanIssue] = []
        defer { planned.issues += issues }
        let key = proposal.id?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        block.planKey = key.isEmpty ? nil : key
        frequency(proposal, field: field, into: &block, issues: &issues)
        block.optionalRoutineIDs = (proposal.optionalRoutines ?? []).compactMap {
            routines.id(for: $0, issues: &issues)
        }
        block.weekAdjustments = weekAdjustments(
            proposal.weekAdjustments ?? [], block: block,
            references: .init(allowed: Set(block.routineIDs + block.optionalRoutineIDs),
                              routines: routines, exercises: exercises),
            field: field, issues: &issues
        )
        block.strengthWindows = strengthWindows(
            proposal.strengthWindows ?? [], block: block, routines: routines, field: field, issues: &issues
        )
        let runs = proposal.runSessions ?? []
        guard !runs.isEmpty else { return }
        guard !key.isEmpty else {
            issues.append(.invalidValue(field: "\(field).id", value: "missing",
                                        expected: "an id, to place runSessions"))
            return
        }
        guard checkSessions(runs, field: field, issues: &issues) else { return }
        block.runSessions = runs.enumerated().compactMap { stored($1, index: $0) }
        planned.runSessions.append(BlockRunSessions(blockKey: key, field: field, sessions: runs))
    }

    /// A checked run session as the block keeps it, so the context can give it back to the assistant.
    private static func stored(_ session: PlanMessage.RunSessionProposal, index: Int) -> TrainingBlock.RunSession? {
        guard let purpose = session.purpose.flatMap(PlannedRun.Purpose.init(rawValue:)) else { return nil }
        var unchecked: [PlanIssue] = []
        return TrainingBlock.RunSession(
            key: sessionKey(session, index: index), purpose: purpose, durationMinutes: session.durationMinutes,
            distanceMeters: session.distanceMeters,
            prescription: session.prescription.flatMap { runPrescription($0, field: "", issues: &unchecked) },
            isOptional: session.required == false, preferredWeekdays: request(session).preferredWeekdays,
            avoidsDayAfterLowerBody: session.avoidDayAfterLowerBody == true
        )
    }

    /// The weekly range around the target. 0 sessions is a block without strength.
    private static func frequency(
        _ proposal: PlanMessage.BlockProposal, field: String, into block: inout TrainingBlock,
        issues: inout [PlanIssue]
    ) {
        let values = [("sessionsPerWeek", proposal.sessionsPerWeek),
                      ("minSessionsPerWeek", proposal.minSessionsPerWeek),
                      ("maxSessionsPerWeek", proposal.maxSessionsPerWeek)]
        for (name, value) in values {
            check(value, sessionsPerWeekRangeV2, "\(field).\(name)", &issues)
        }
        block.minSessionsPerWeek = proposal.minSessionsPerWeek
        block.maxSessionsPerWeek = proposal.maxSessionsPerWeek
        let target = block.plannedSessionsPerWeek
        if let minimum = proposal.minSessionsPerWeek, minimum > target {
            issues.append(.invalidValue(field: "\(field).minSessionsPerWeek", value: "\(minimum)",
                                        expected: "at most the target, \(target)"))
        }
        if let maximum = proposal.maxSessionsPerWeek, maximum < target {
            issues.append(.invalidValue(field: "\(field).maxSessionsPerWeek", value: "\(maximum)",
                                        expected: "at least the target, \(target)"))
        }
    }

    static func weekAdjustments(
        _ proposals: [PlanMessage.WeekAdjustmentProposal], block: TrainingBlock, references: VariantReferences,
        field: String, issues: inout [PlanIssue]
    ) -> [TrainingBlock.WeekAdjustment] {
        var seen = Set<Int>()
        let weeks = max(1, block.plannedWeeks ?? 0)
        return proposals.enumerated().compactMap { item, proposal in
            let path = "\(field).weekAdjustments[\(item)]"
            let before = issues.count
            let week = proposal.week ?? 0
            if !(1...weeks).contains(week) {
                issues.append(.invalidValue(field: "\(path).week", value: proposal.week.map(String.init) ?? "missing",
                                            expected: "1 to \(weeks)"))
            } else if !seen.insert(week).inserted {
                issues.append(.invalidValue(field: "\(path).week", value: "\(week)", expected: "one entry per week"))
            }
            check(proposal.setsMultiplier, multiplierRange, "\(path).setsMultiplier", &issues)
            check(proposal.rpeOffset, rpeOffsetRange, "\(path).rpeOffset", &issues)
            check(proposal.runDoseMultiplier, multiplierRange, "\(path).runDoseMultiplier", &issues)
            let variants = proposal.routineVariants.map {
                routineVariants($0, references: references,
                                field: "\(path).routineVariants", issues: &issues)
            }
            guard issues.count == before else { return nil }
            return .init(week: week, setsMultiplier: proposal.setsMultiplier, rpeOffset: proposal.rpeOffset,
                         runDoseMultiplier: proposal.runDoseMultiplier, routineVariants: variants)
        }
    }

    /// Checks every run session once, so a wrong value is reported once and not for every week.
    private static func checkSessions(
        _ sessions: [PlanMessage.RunSessionProposal], field: String, issues: inout [PlanIssue]
    ) -> Bool {
        let before = issues.count
        var keys = Set<String>()
        for (index, session) in sessions.enumerated() {
            let path = "\(field).runSessions[\(index)]"
            if !keys.insert(sessionKey(session, index: index)).inserted {
                issues.append(.duplicateRun(id: sessionKey(session, index: index)))
            }
            if session.purpose.flatMap(PlannedRun.Purpose.init(rawValue:)).map(sessionPurposes.contains) != true {
                issues.append(.invalidValue(field: "\(path).purpose", value: session.purpose ?? "missing",
                                            expected: "easy, intervals, tempo, threshold or long"))
            }
            check(session.durationMinutes, runDurationRange, "\(path).durationMinutes", &issues)
            check(session.distanceMeters, runDistanceRange, "\(path).distanceMeters", &issues)
            for (item, day) in (session.preferredDays ?? []).enumerated()
            where !weekdays.contains(day.lowercased()) {
                issues.append(.invalidValue(field: "\(path).preferredDays[\(item)]", value: day,
                                            expected: "monday to sunday"))
            }
            if let prescription = session.prescription {
                _ = runPrescription(prescription, field: "\(path).prescription", issues: &issues)
            }
        }
        return issues.count == before
    }

    static func sessionKey(_ session: PlanMessage.RunSessionProposal, index: Int) -> String {
        let id = session.id?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return id.isEmpty ? "s\(index + 1)" : id
    }

    // MARK: - Placing run sessions

    /// Every week of each block, its run sessions as dated runs (`RunSessionPlacement`). The same reply gives the
    /// same days: the plan's own earlier runs do not block a day, and those the athlete completed, moved or
    /// postponed stay as they are. Weeks already over are skipped.
    static func sessionRuns(
        stored: [PlannedRun], taken: Set<CalendarDay>, placement: RunPlacement, into planned: inout PlanImport
    ) -> [RunItem] {
        var items: [RunItem] = []
        var busy = taken
        let extends = planned.extendsPlan
        for template in planned.runSessions {
            guard let block = planned.blocks.first(where: { $0.planKey == template.blockKey }),
                  let weeks = block.plannedWeeks, weeks > 0 else { continue }
            let keys = template.sessions.enumerated().map { sessionKey($1, index: $0) }
            let runKey = { (key: String, week: Int) in "\(template.blockKey)/\(key)/w\(week)" }
            let own = block.sessionRunIDs
            let stays = { (run: PlannedRun) in run.completion != nil || run.isAdjusted || run.isPostponed }
            let kept = Set(stored.filter { own.contains($0.id) && stays($0) }.map(\.id))
            let staying = stored.filter { own.contains($0.id) ? kept.contains($0.id) : extends || stays($0) }
            busy.formUnion(staying.map(\.day))
            for week in 1...weeks {
                let first = block.start.adding(days: (week - 1) * 7, calendar: placement.calendar)
                let days = (0..<7).map { first.adding(days: $0, calendar: placement.calendar) }
                guard let last = days.last, last >= placement.today else { continue }
                let pending = keys.indices.filter {
                    !kept.contains(TrainingBlock.runID(blockKey: template.blockKey, session: keys[$0], week: week))
                }
                // Required sessions get first choice of the week's eligible days. Keep declaration order within
                // each group so IDs and placement preferences remain stable.
                let placementOrder = pending.sorted {
                    (template.sessions[$0].required == false ? 1 : 0)
                        < (template.sessions[$1].required == false ? 1 : 0)
                }
                let placed = RunSessionPlacement.days(
                    for: placementOrder.map { request(template.sessions[$0]) }, week: days, busy: busy,
                    lowerBody: placement.lowerBodyDays, earliest: placement.today, calendar: placement.calendar
                )
                let dose = block.adjustment(week: week)?.runDoseMultiplier ?? 1
                for (index, day) in zip(placementOrder, placed) {
                    guard let day else {
                        if first >= placement.today {
                            planned.warnings.append(.runSessionNotPlaced(block: block.name ?? template.blockKey,
                                                                         session: keys[index], week: week))
                        }
                        continue
                    }
                    busy.insert(day)
                    let proposal = dated(template.sessions[index], id: runKey(keys[index], week), dose: dose)
                    items.append(RunItem(proposal: proposal, field: "\(template.field).runSessions[\(index)]",
                                         day: day))
                }
            }
        }
        return items
    }

    /// Future runs of the blocks this import rewrites that it does not place again: sessions or weeks the reply no
    /// longer has, or blocks it replaces. Completed runs and runs the athlete moved or postponed stay.
    static func droppedSessionRuns(
        stored: [PlannedRun], declared: [TrainingBlock], planned: PlanImport, today: CalendarDay
    ) -> [PlanImport.RunChange] {
        guard let start = planned.blocks.first?.start else { return [] }
        let rewritten = planned.extendsPlan
            ? declared.filter { $0.planKey.map(planned.updatedBlockKeys.contains) ?? false }
            : declared.filter { $0.isDeclared && $0.start >= start }
        let previous = rewritten.reduce(into: Set<UUID>()) { $0.formUnion($1.sessionRunIDs) }
        let touched = Set(planned.runs.map(\.run.id))
        return stored.filter { run in
            previous.contains(run.id) && !touched.contains(run.id) && run.day >= today && run.completion == nil
                && !run.isAdjusted && !run.isPostponed
        }.map { .init(run: $0, action: .remove) }
    }

    private static func request(_ session: PlanMessage.RunSessionProposal) -> RunSessionPlacement.Request {
        RunSessionPlacement.Request(
            preferredWeekdays: (session.preferredDays ?? []).compactMap { day in
                weekdays.firstIndex(of: day.lowercased()).map { $0 + 1 }
            },
            avoidsDayAfterLowerBody: session.avoidDayAfterLowerBody == true
        )
    }

    /// One week of a run session, with the week's dose.
    private static func dated(
        _ session: PlanMessage.RunSessionProposal, id: String, dose: Double
    ) -> PlanMessage.RunProposal {
        let scaled = { (value: Int?) in value.map { max(1, Int((Double($0) * dose).rounded())) } }
        let minutes = scaled(session.durationMinutes)
        let meters = scaled(session.distanceMeters)
        return PlanMessage.RunProposal(
            id: id, purpose: session.purpose, durationMinutes: minutes,
            distanceMeters: meters,
            prescription: session.prescription.map { withDose($0, dose: dose, minutes: minutes, meters: meters) },
            required: session.required
        )
    }

    /// The prescription of a week with the dose: fewer or more repetitions (at least one) of the same work and
    /// recovery. The fixed warm-up and cool-down can leave a timed structure over the scaled duration; then one
    /// repetition at a time goes (never the last) until it fits. Distance structures use the same rule when all
    /// parts are measured in metres.
    private static func withDose(
        _ prescription: PlanMessage.RunPrescriptionProposal, dose: Double, minutes: Int?, meters: Int?
    ) -> PlanMessage.RunPrescriptionProposal {
        guard let repetitions = prescription.repetitions, repetitions > 0, dose != 1 else { return prescription }
        var result = prescription
        result.repetitions = max(1, Int((Double(repetitions) * dose).rounded()))
        if let minutes {
            while let count = result.repetitions, count > 1,
                  let total = structureMinutes(result), total > minutes + structureToleranceMinutes {
                result.repetitions = count - 1
            }
        }
        if let meters, result.workMeters != nil, result.workSeconds == nil, result.recoverySeconds == nil,
           result.warmUpMinutes == nil, result.coolDownMinutes == nil {
            while let count = result.repetitions, count > 1,
                  let work = result.workMeters,
                  count * (work + (result.recoveryMeters ?? 0)) > meters + structureToleranceMeters {
                result.repetitions = count - 1
            }
        }
        return result
    }

    /// Days with a dated strength entry whose routine (stored or imported now) trains the legs.
    static func lowerBodyDays(
        _ profile: AthleteProfile?, routines: [Routine], planned: [PlanImport.RoutineChange], exercises: [Exercise]
    ) -> Set<CalendarDay> {
        let entries = profile?.goal?.scheduledStrength ?? []
        guard !entries.isEmpty else { return [] }
        var byID = Dictionary(routines.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for change in planned { byID[change.routine.id] = change.routine }
        let legs = Set(exercises.filter { $0.primaryMuscles.contains { $0.region == .lower } }.map(\.id))
        return Set(entries.filter { entry in
            entry.routineID.flatMap { byID[$0] }.map { $0.exerciseIDs.contains(where: legs.contains) } ?? false
        }.map(\.day))
    }

    // MARK: - Routine kinds and holds

    static func routineKind(_ value: String?, field: String, issues: inout [PlanIssue]) -> Routine.Kind? {
        guard let value else { return nil }
        guard let kind = Routine.Kind(rawValue: value) else {
            issues.append(.invalidValue(field: field, value: value, expected: "strength, skill or mobility"))
            return nil
        }
        return kind
    }

    /// The routine's timed holds, or `nil` if any is wrong. Exercise names are checked by `prescriptions`.
    static func holds(
        _ proposals: [PlanMessage.PrescriptionProposal], in exercises: [Exercise], field: String,
        lookup: ExerciseLookup, issues: inout [PlanIssue]
    ) -> [RoutineHold]? {
        let before = issues.count
        var result: [RoutineHold] = []
        for (item, proposal) in proposals.enumerated() {
            guard let hold = proposal.hold else { continue }
            let path = "\(field).prescriptions[\(item)].hold"
            if proposal.scheme != nil {
                issues.append(.invalidValue(field: path, value: "scheme and hold", expected: "a scheme or a hold"))
            }
            var unchecked: [PlanIssue] = []
            guard let name = proposal.exercise, let exercise = lookup.resolve(name, issues: &unchecked),
                  exercises.contains(where: { $0.id == exercise.id }) else { continue }
            if exercise.effectiveProgressionProfile != .isometric {
                issues.append(.invalidValue(field: path, value: exercise.name, expected: "a hold exercise, e.g. Plank"))
            }
            let sets = hold.sets ?? 0
            let seconds = hold.seconds ?? 0
            if !holdSetRange.contains(sets) {
                issues.append(.invalidValue(field: "\(path).sets", value: hold.sets.map(String.init) ?? "missing",
                                            expected: "1 to 10"))
            }
            if !holdSecondsRange.contains(seconds) {
                issues.append(.invalidValue(field: "\(path).seconds",
                                            value: hold.seconds.map(String.init) ?? "missing", expected: "1 to 600"))
            }
            result.append(RoutineHold(exerciseID: exercise.id, sets: sets, seconds: seconds))
        }
        return issues.count == before ? result : nil
    }

    static func check(_ value: Double?, _ range: ClosedRange<Double>, _ field: String, _ issues: inout [PlanIssue]) {
        guard let value, !range.contains(value) else { return }
        issues.append(.invalidValue(field: field, value: "\(value)",
                                    expected: "\(range.lowerBound) to \(range.upperBound)"))
    }
}
