import Analytics
import Domain
import Foundation

/// Something in an AI reply that stops the import. Each one is explained to the user and, in English, to the AI.
public enum PlanIssue: Hashable, Sendable {
    case unreadable(PlanMessageReader.Failure)
    case empty
    case unnamedRoutine(index: Int)
    case emptyRoutine(name: String)
    case duplicateRoutine(id: String)
    case unknownExercise(name: String, closest: String?)
    case missingExercise(index: Int)
    case invalidValue(field: String, value: String, expected: String)
    /// A block names a routine that is neither in the plan nor in the app.
    case unknownRoutine(name: String)
    /// A routine prescribes an exercise it does not have.
    case prescriptionOutsideRoutine(routine: String, exercise: String)
    /// Runs, a running goal or a discipline priority need a hybrid goal. `field` names what asked for it.
    case needsHybridGoal(field: String)
    /// A run to update or remove has already been completed.
    case completedRun(field: String)
    /// A run to remove is not among the planned runs.
    case unknownRun(id: String)
    case duplicateRun(id: String)
    /// The plan would replace or change a declared block that has already ended.
    case rewritesPastBlock(name: String)
    /// After the import, a declared block would end after the next one starts.
    case overlappingBlocks(first: String, second: String)
}

/// An import preview note that does not block the import.
public enum PlanWarning: Hashable, Sendable {
    /// A field the format does not have, or one that does not apply (e.g. `reps` in a double progression).
    case ignoredField(String)
    case unreducedDeload(block: String)
    case sessionDuration(routine: String, minutes: Int, limit: Int)
    case weeklyVolume(block: String, muscle: MuscleGroup, sets: Double, guide: Double)
    /// A planned run past the single-session ceiling of its day (`SessionCeiling`, ADR-0043).
    case runOverSessionCeiling(day: CalendarDay, ceiling: SessionCeiling.Warning)
    /// A planned hard run the day after dated leg strength (`ConcurrentFatigue`, ADR-0060).
    case hardRunAfterLegStrength(day: CalendarDay)
    /// A week of a block's run session found no day: every day had a run or was ruled out by its spacing.
    case runSessionNotPlaced(block: String, session: String, week: Int)
    /// The warm-up, repetitions and cool-down of a run add up to more minutes than its duration.
    case runStructureOverDuration(day: CalendarDay, structureMinutes: Int, durationMinutes: Int)
    /// The repetitions of a run add up to more metres than its distance.
    case runStructureOverDistance(day: CalendarDay, structureMeters: Int, distanceMeters: Int)
}

/// What importing an AI reply would change, computed before anything is saved.
public struct PlanImport: Hashable, Sendable {
    public struct RoutineChange: Hashable, Sendable {
        public let routine: Routine
        /// Replaces a routine that already exists (same id from an earlier import, or the same name).
        public let isUpdate: Bool
        /// The routine's exercises, in order.
        public let exercises: [Exercise]

        public var exerciseNames: [String] { exercises.map(\.name) }
    }

    public struct SettingsChange: Hashable, Sendable {
        public let exercise: Exercise
        public let settings: ProgressionSettings
        /// The exercise already had its own settings.
        public let isUpdate: Bool
    }

    public var routines: [RoutineChange] = []
    public var settings: [SettingsChange] = []
    /// Declared blocks of the plan, one after another, with their routines.
    public var blocks: [TrainingBlock] = []
    /// v2: the goal fields the plan sets.
    public var goal: GoalChange?
    /// v2: planned runs added, updated or removed.
    public var runs: [RunChange] = []
    /// Extend mode: the plan's blocks follow the declared ones and nothing planned is removed.
    public var extendsPlan = false
    /// Extend mode: keys of declared blocks the plan updates in place.
    public var updatedBlockKeys: Set<String> = []
    /// Run sessions of the plan's blocks, placed as runs once the blocks' dates are known.
    var runSessions: [BlockRunSessions] = []
    public var issues: [PlanIssue] = []
    public var warnings: [PlanWarning] = []

    /// Imports are all or nothing: any issue blocks them, so a half-applied plan never happens.
    public var canImport: Bool {
        issues.isEmpty && !(routines.isEmpty && settings.isEmpty && blocks.isEmpty && goal == nil && runs.isEmpty)
    }

    public init(
        routines: [RoutineChange] = [], settings: [SettingsChange] = [], blocks: [TrainingBlock] = [],
        issues: [PlanIssue] = [], warnings: [PlanWarning] = []
    ) {
        self.routines = routines
        self.settings = settings
        self.blocks = blocks
        self.issues = issues
        self.warnings = warnings
    }

    /// Declared blocks after the import: blocks that start before the plan are kept, later ones are replaced. In
    /// extend mode, blocks with a key already declared are updated in place and the others are added after them.
    public func applying(to declared: [TrainingBlock]) -> [TrainingBlock] {
        guard let start = blocks.first?.start else { return declared }
        guard extendsPlan else { return declared.filter { !$0.isDeclared || $0.start < start } + blocks }
        let updates = Dictionary(
            blocks.compactMap { block in block.planKey.map { ($0, block) } }, uniquingKeysWith: { first, _ in first }
        )
        let kept = declared.map { block in block.planKey.flatMap { updates[$0] } ?? block }
        return kept + blocks.filter { $0.planKey.map { !updatedBlockKeys.contains($0) } ?? true }
    }
}

/// Turns an `overreach.plan` message into changes against the user's data (ADR-0017). Pure.
public enum PlanImporter {
    private struct SkillGoalContext {
        let kind: Routine.Kind?
        let exercises: [Exercise]
        let lookup: ExerciseLookup
    }
    static let focusValues = "strength, hypertrophy, mixed or endurance"
    static let setRange = 1...10
    static let repRange = 1...50
    static let rpeRange = 5.0...10.0
    static let incrementRange = 0.0...20.0
    static let weekRange = 1...52
    static let sessionsPerWeekRange = 1...14

    public static func failed(_ failure: PlanMessageReader.Failure) -> PlanImport {
        PlanImport(issues: [.unreadable(failure)])
    }

    /// - Parameters:
    ///   - profile: the stored goal, planned runs and declared blocks that a v2 plan extends or changes.
    ///   - today: the first day of the plan when it gives no `startDate`.
    public static func plan(
        _ message: PlanMessage, exercises: [Exercise], routines: [Routine], settings: [UUID: ProgressionSettings],
        profile: AthleteProfile? = nil, recentRuns: [RunActivity] = [], today: CalendarDay = CalendarDay(Date()),
        calendar: Calendar = .current
    ) -> PlanImport {
        let lookup = ExerciseLookup(exercises)
        var result = PlanImport(warnings: message.ignoredFields.map(PlanWarning.ignoredField))
        var keys = Set<String>()
        var routineIDs = Set<UUID>()
        var routineIndex = RoutineIndex(existing: routines)
        for (index, proposal) in (message.routines ?? []).enumerated() {
            for (item, prescription) in (proposal.prescriptions ?? []).enumerated() {
                let field = "routines[\(index)].prescriptions[\(item)].scheme"
                result.warnings += inapplicableFields(of: prescription.scheme, field: field)
            }
            if let change = routine(proposal, index: index, lookup: lookup, existing: routines, keys: &keys,
                                    issues: &result.issues) {
                guard routineIDs.insert(change.routine.id).inserted else {
                    result.issues.append(.invalidValue(field: "routines[\(index)].id", value: change.routine.name,
                                                       expected: "a different routine for each entry"))
                    continue
                }
                result.routines.append(change)
                routineIndex.add(proposal, routine: change.routine)
            }
        }
        let isV2 = message.version >= 2
        if isV2, let mode = message.mode, !["replace", "extend"].contains(mode) {
            result.issues.append(.invalidValue(field: "mode", value: mode, expected: "replace or extend"))
        }
        result.extendsPlan = message.isExtending
        let planStart = firstDay(message.startDate, today: today, issues: &result.issues)
        if !(message.blocks ?? []).isEmpty {
            blocks(message, from: planStart, routines: routineIndex, exercises: lookup, calendar: calendar,
                   into: &result)
            place(&result, declared: profile?.declaredBlocks ?? [], today: today, calendar: calendar)
        }
        if isV2 {
            // Weeks of runs count from the plan's first block, or from its start when it has none.
            let placement = RunPlacement(
                planStart: result.blocks.first?.start ?? planStart, today: today, calendar: calendar,
                recentRuns: recentRuns, lowerBodyDays: lowerBodyDays(
                    profile, routines: routines, planned: result.routines, exercises: exercises
                )
            )
            hybrid(message, profile: profile, lookup: lookup, placement: placement, into: &result)
        }
        for (index, proposal) in (message.exerciseSettings ?? []).enumerated() {
            result.warnings += inapplicableFields(of: proposal.scheme, field: "exerciseSettings[\(index)].scheme")
            if let change = exerciseSettings(proposal, index: index, lookup: lookup, stored: settings,
                                             issues: &result.issues) {
                result.settings.removeAll { $0.exercise.id == change.exercise.id }  // the last one wins
                result.settings.append(change)
            }
        }
        if result.issues.isEmpty {
            result.warnings += PlanWorkload.warnings(
                for: message, planned: result, existing: routines, exercises: exercises, settings: settings
            )
        }
        if (message.routines ?? []).isEmpty && (message.exerciseSettings ?? []).isEmpty
            && (message.blocks ?? []).isEmpty && (!isV2 || message.goal == nil && (message.runs ?? []).isEmpty) {
            result.issues.append(.empty)
        }
        return result
    }

    // MARK: - Routines

    private static func routine(
        _ proposal: PlanMessage.RoutineProposal, index: Int, lookup: ExerciseLookup, existing: [Routine],
        keys: inout Set<String>, issues: inout [PlanIssue]
    ) -> PlanImport.RoutineChange? {
        let name = proposal.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !name.isEmpty else {
            issues.append(.unnamedRoutine(index: index))
            return nil
        }
        if let limit = proposal.maxDurationMinutes, !(1...1440).contains(limit) {
            issues.append(.invalidValue(field: "routines[\(index)].maxDurationMinutes",
                                        value: "\(limit)", expected: "1 to 1440"))
        }
        let explicitID = proposal.id?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let key = explicitID.isEmpty ? ExerciseLookup.normalize(name) : explicitID
        guard keys.insert(key).inserted else {
            issues.append(.duplicateRoutine(id: key))
            return nil
        }
        let focus = self.focus(proposal.focus, field: "routines[\(index)].focus", issues: &issues)
        let kind = routineKind(proposal.kind, field: "routines[\(index)].kind", issues: &issues)
        let names = proposal.exercises ?? []
        guard !names.isEmpty else {
            issues.append(.emptyRoutine(name: name))
            return nil
        }
        let resolved = names.compactMap { lookup.resolve($0, issues: &issues) }
        guard resolved.count == names.count else { return nil }

        guard let prescriptions = prescriptions(
            proposal.prescriptions ?? [], in: (name, resolved), field: "routines[\(index)]", lookup: lookup,
            issues: &issues
        ), let holds = holds(proposal.prescriptions ?? [], in: resolved, field: "routines[\(index)]",
                             lookup: lookup, issues: &issues)
        else { return nil }
        let skillGoal = skillGoal(proposal.skillGoal, field: "routines[\(index)].skillGoal",
                                  context: SkillGoalContext(kind: kind, exercises: resolved, lookup: lookup),
                                  issues: &issues)

        let stableID = UUID.stable("ai-routine|\(key)")
        let match = existing.first { $0.id == stableID }
            ?? existing.first { $0.id.uuidString == explicitID.uppercased() }  // an id from the context pack
            ?? existing.first { ExerciseLookup.normalize($0.name) == ExerciseLookup.normalize(name) }
        if let match, !match.pairs.isEmpty {
            issues.append(
                .invalidValue(
                    field: "routines[\(index)]", value: name,
                    expected: "unpair this routine in Train "
                        + "before replacing it with a serial AI plan"))
            return nil
        }
        let routine = Routine(
            id: match?.id ?? stableID, name: name, focus: focus, exerciseIDs: resolved.map(\.id),
            prescriptions: prescriptions, kind: kind, holds: holds, skillGoal: skillGoal
        )
        let ordered = routine.exerciseIDs.compactMap { id in resolved.first { $0.id == id } }
        return .init(routine: routine, isUpdate: match != nil, exercises: ordered)
    }

    private static func skillGoal(
        _ proposal: PlanMessage.SkillGoalProposal?, field: String, context: SkillGoalContext,
        issues: inout [PlanIssue]
    ) -> SkillGoal? {
        guard let proposal else { return nil }
        guard context.kind == .skill else {
            issues.append(.invalidValue(field: field, value: "present", expected: "a goal on a skill routine"))
            return nil
        }
        guard let value = proposal.measure, let measure = SkillGoal.Measure(rawValue: value) else {
            issues.append(.invalidValue(field: "\(field).measure", value: proposal.measure ?? "missing",
                                        expected: "holdSeconds, reps or level"))
            return nil
        }
        switch measure {
        case .holdSeconds, .reps:
            return measuredSkillGoal(proposal, measure: measure, field: field, context: context, issues: &issues)
        case .level:
            return levelSkillGoal(proposal, field: field, context: context, issues: &issues)
        }
    }

    private static func measuredSkillGoal(
        _ proposal: PlanMessage.SkillGoalProposal, measure: SkillGoal.Measure, field: String,
        context: SkillGoalContext, issues: inout [PlanIssue]
    ) -> SkillGoal? {
        let target = proposal.target ?? 0
        let range = measure == .holdSeconds ? 1...600 : 1...50
        guard range.contains(target) else {
            issues.append(.invalidValue(field: "\(field).target", value: "\(target)",
                                        expected: "\(range.lowerBound) to \(range.upperBound)"))
            return nil
        }
        guard let name = proposal.exercise, let exercise = context.lookup.resolve(name, issues: &issues) else {
            if proposal.exercise == nil {
                issues.append(.invalidValue(field: "\(field).exercise", value: "missing",
                                            expected: "one exercise in the routine"))
            }
            return nil
        }
        guard context.exercises.contains(where: { $0.id == exercise.id }) else {
            issues.append(.invalidValue(field: "\(field).exercise", value: name,
                                        expected: "an exercise in this routine"))
            return nil
        }
        return SkillGoal(measure: measure, exerciseID: exercise.id, target: target)
    }

    private static func levelSkillGoal(
        _ proposal: PlanMessage.SkillGoalProposal, field: String, context: SkillGoalContext,
        issues: inout [PlanIssue]
    ) -> SkillGoal? {
        guard let names = proposal.levels, names.count >= 2 else {
            issues.append(.invalidValue(field: "\(field).levels", value: "missing or too short",
                                        expected: "at least two ordered exercises in the routine"))
            return nil
        }
        let resolved = names.compactMap { context.lookup.resolve($0, issues: &issues) }
        guard resolved.count == names.count, Set(resolved.map(\.id)).count == resolved.count,
              resolved.allSatisfy({ level in context.exercises.contains(where: { $0.id == level.id }) }) else {
            issues.append(.invalidValue(field: "\(field).levels", value: names.joined(separator: ", "),
                                        expected: "unique exercises in this routine"))
            return nil
        }
        let target = proposal.target ?? 0
        guard (1...resolved.count).contains(target) else {
            issues.append(.invalidValue(field: "\(field).target", value: "\(target)",
                                        expected: "1 to \(resolved.count)"))
            return nil
        }
        return SkillGoal(measure: .level, levels: resolved.map(\.id), target: target)
    }

    // MARK: - Exercise settings

    private static func exerciseSettings(
        _ proposal: PlanMessage.SettingsProposal, index: Int, lookup: ExerciseLookup,
        stored: [UUID: ProgressionSettings], issues: inout [PlanIssue]
    ) -> PlanImport.SettingsChange? {
        guard let name = proposal.exercise, !name.trimmingCharacters(in: .whitespaces).isEmpty else {
            issues.append(.missingExercise(index: index))
            return nil
        }
        guard let exercise = lookup.resolve(name, issues: &issues) else { return nil }
        let field = "exerciseSettings[\(index)]"
        let before = issues.count
        var settings = ProgressionTargets.settings(for: exercise, stored: stored[exercise.id])
        if proposal.focus != nil, let focus = self.focus(proposal.focus, field: "\(field).focus", issues: &issues) {
            settings = settings.declaring(focus, exercise: exercise)
        }
        if let scheme = proposal.scheme {
            if let parsed = self.scheme(scheme, field: "\(field).scheme", issues: &issues) {
                settings.scheme = parsed
            }
        }
        if let increment = proposal.incrementKg {
            if incrementRange.contains(increment) {
                settings.incrementKg = increment
            } else {
                issues.append(.invalidValue(field: "\(field).incrementKg", value: "\(increment)", expected: "0 to 20"))
            }
        }
        if let isMainLift = proposal.isMainLift {
            settings.isMainLift = isMainLift
        }
        guard issues.count == before else { return nil }
        return .init(exercise: exercise, settings: settings, isUpdate: stored[exercise.id] != nil)
    }

    static func focus(_ value: String?, field: String, issues: inout [PlanIssue]) -> TrainingFocus? {
        guard let value else { return nil }
        guard let focus = TrainingFocus(rawValue: value.lowercased()) else {
            issues.append(.invalidValue(field: field, value: value, expected: focusValues))
            return nil
        }
        return focus
    }

    private static func scheme(
        _ proposal: PlanMessage.SchemeProposal, field: String, issues: inout [PlanIssue]
    ) -> ProgressionScheme? {
        let before = issues.count
        let check = { (name: String, value: Int?, range: ClosedRange<Int>, issues: inout [PlanIssue]) -> Int in
            guard let value, range.contains(value) else {
                issues.append(.invalidValue(field: "\(field).\(name)", value: value.map(String.init) ?? "missing",
                                            expected: "\(range.lowerBound) to \(range.upperBound)"))
                return range.lowerBound
            }
            return value
        }
        let sets = check("sets", proposal.sets, setRange, &issues)
        let rpe = proposal.targetRPE ?? 8
        if !rpeRange.contains(rpe) {
            issues.append(.invalidValue(field: "\(field).targetRPE", value: "\(rpe)", expected: "5 to 10"))
        }
        let scheme: ProgressionScheme?
        switch proposal.type {
        case "doubleProgression":
            let minReps = check("minReps", proposal.minReps, repRange, &issues)
            let maxReps = check("maxReps", proposal.maxReps, repRange, &issues)
            if minReps > maxReps {
                issues.append(.invalidValue(field: "\(field).minReps", value: "\(minReps)",
                                            expected: "at most maxReps (\(maxReps))"))
            }
            scheme = .doubleProgression(sets: sets, minReps: minReps, maxReps: maxReps, targetRPE: rpe)
        case "linearLoad":
            scheme = .linearLoad(sets: sets, reps: check("reps", proposal.reps, repRange, &issues), targetRPE: rpe)
        case "rpeBased":
            scheme = .rpeBased(sets: sets, reps: check("reps", proposal.reps, repRange, &issues), targetRPE: rpe)
        case "repCycle":
            let blocks = proposal.repBlocks ?? []
            if blocks.isEmpty || !blocks.allSatisfy(repRange.contains) {
                issues.append(.invalidValue(field: "\(field).repBlocks", value: "\(blocks)",
                                            expected: "a list of reps from 1 to 50"))
            }
            scheme = .repCycle(sets: sets, repBlocks: blocks, targetRPE: rpe)
        default:
            issues.append(.invalidValue(field: "\(field).type", value: proposal.type ?? "missing",
                                        expected: "doubleProgression, linearLoad, repCycle or rpeBased"))
            scheme = nil
        }
        return issues.count == before ? scheme : nil
    }

    /// Fields of a scheme that its type does not use.
    private static func inapplicableFields(of scheme: PlanMessage.SchemeProposal?, field: String) -> [PlanWarning] {
        guard let scheme else { return [] }
        let present: [(String, Bool)] = [
            ("minReps", scheme.minReps != nil), ("maxReps", scheme.maxReps != nil), ("reps", scheme.reps != nil),
            ("repBlocks", scheme.repBlocks != nil),
        ]
        let used: Set<String> = switch scheme.type {
        case "doubleProgression": ["minReps", "maxReps"]
        case "linearLoad", "rpeBased": ["reps"]
        case "repCycle": ["repBlocks"]
        default: ["minReps", "maxReps", "reps", "repBlocks"]  // the type itself is reported as an issue
        }
        return present.filter { $0.1 && !used.contains($0.0) }.map { .ignoredField("\(field).\($0.0)") }
    }
}

// MARK: - Per-routine prescriptions and blocks (issue #34, ADR-0019)

extension PlanImporter {
    /// The routine's own schemes, or `nil` if any of them is wrong.
    fileprivate static func prescriptions(
        _ proposals: [PlanMessage.PrescriptionProposal], in routine: (name: String, exercises: [Exercise]),
        field: String, lookup: ExerciseLookup, issues: inout [PlanIssue]
    ) -> [RoutinePrescription]? {
        let before = issues.count
        var result: [RoutinePrescription] = []
        for (item, proposal) in proposals.enumerated() {
            let path = "\(field).prescriptions[\(item)]"
            guard let name = proposal.exercise else {
                issues.append(.invalidValue(field: "\(path).exercise", value: "missing", expected: "an exercise"))
                continue
            }
            guard let exercise = lookup.resolve(name, issues: &issues) else { continue }
            guard routine.exercises.contains(where: { $0.id == exercise.id }) else {
                issues.append(.prescriptionOutsideRoutine(routine: routine.name, exercise: exercise.name))
                continue
            }
            guard let proposed = proposal.scheme else {
                // A hold has timed sets instead of a scheme (`holds`).
                if proposal.hold == nil {
                    issues.append(.invalidValue(field: "\(path).scheme", value: "missing", expected: "a scheme"))
                }
                continue
            }
            if let rest = proposal.restSeconds, !(1...900).contains(rest) {
                issues.append(.invalidValue(field: "\(path).restSeconds", value: "\(rest)", expected: "1 to 900"))
            }
            if let parsed = scheme(proposed, field: "\(path).scheme", issues: &issues) {
                result.append(RoutinePrescription(
                    exerciseID: exercise.id, scheme: parsed, restSeconds: proposal.restSeconds
                ))
            }
        }
        return issues.count == before ? result : nil
    }

    /// The plan's `startDate`, or `today` when it has none.
    fileprivate static func firstDay(_ text: String?, today: CalendarDay, issues: inout [PlanIssue]) -> CalendarDay {
        guard let text else { return today }
        guard let day = day(text) else {
            issues.append(.invalidValue(field: "startDate", value: text, expected: "a date like 2027-01-04"))
            return today
        }
        return day
    }

    /// `2027-01-04` as a calendar day.
    static func day(_ text: String) -> CalendarDay? {
        let parts = text.trimmingCharacters(in: .whitespaces).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        return CalendarDay(year: parts[0], month: parts[1], day: parts[2])
    }
}

/// Routines a block can name: those of the plan (by id or name), then those already in the app (imported with that
/// id, its id from the context pack, or its name).
struct RoutineIndex {
    let existing: [Routine]
    private var byKey: [String: UUID] = [:]
    private var imported: [UUID: Routine] = [:]

    init(existing: [Routine]) {
        self.existing = existing
    }

    mutating func add(_ proposal: PlanMessage.RoutineProposal, routine: Routine) {
        imported[routine.id] = routine
        let keys = [proposal.id, proposal.name]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        for key in keys { byKey[ExerciseLookup.normalize(key)] = routine.id }
    }

    func routine(id: UUID) -> Routine? {
        imported[id] ?? existing.first { $0.id == id }
    }

    func id(for reference: String, issues: inout [PlanIssue]) -> UUID? {
        if let id = id(for: reference) { return id }
        issues.append(.unknownRoutine(name: reference))
        return nil
    }

    func id(for reference: String) -> UUID? {
        let key = ExerciseLookup.normalize(reference)
        if let id = byKey[key] { return id }
        let trimmed = reference.trimmingCharacters(in: .whitespacesAndNewlines)
        let imported = UUID.stable("ai-routine|\(trimmed)")
        let contextID = UUID(uuidString: trimmed)
        if let routine = existing.first(where: {
            $0.id == imported || $0.id == contextID || ExerciseLookup.normalize($0.name) == key
        }) {
            return routine.id
        }
        return nil
    }
}

/// Exercises by name or alias, ignoring case, accents and extra spaces. Unknown names suggest the closest one.
struct ExerciseLookup {
    private var byKey: [String: Exercise] = [:]
    private let catalog: [Exercise]

    init(_ exercises: [Exercise]) {
        catalog = exercises
        for exercise in exercises {
            for name in exercise.knownNames where byKey[Self.normalize(name)] == nil {
                byKey[Self.normalize(name)] = exercise
            }
        }
    }

    func resolve(_ name: String, issues: inout [PlanIssue]) -> Exercise? {
        if let exercise = byKey[Self.normalize(name)] {
            return exercise
        }
        let probe = Exercise(name: name, primaryMuscles: [])
        let closest = ExerciseSuggestions.similar(to: probe, in: catalog, limit: 1).first?.exercise.name
        issues.append(.unknownExercise(name: name, closest: closest))
        return nil
    }

    static func normalize(_ name: String) -> String {
        name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }
}
