import Analytics
import Domain
import Foundation
import Observation
import PresentationKit
import TrainingServices

/// One routine as shown in the list.
public struct RoutineRow: Identifiable, Hashable, Sendable {
    public let routine: Routine
    /// "Squat, Leg Press, Calf Raise"
    public let exerciseList: String
    public let focus: String?
    /// The plan's or the rotation's next session.
    public var isNext: Bool = false
    /// "Done 3 weeks ago", "Not done yet"
    public var lastDone: String?
    /// An optional routine of the running block (skill, mobility): offered, never counted as planned or missed.
    public var isOptional: Bool = false
    /// "Skill" or "Mobility"; `nil` for a strength routine.
    public var kindLabel: String? { routine.nonStrengthKindName }
    /// "Next" on the next session, "Optional" on an optional routine of the running block.
    public var badge: String? {
        if isNext { return L10n.text("Next") }
        return isOptional ? L10n.text("Optional") : nil
    }
    /// "Mobility · Hip focus · Done 3 weeks ago"
    public var caption: String { [kindLabel, focus, lastDone].compactMap(\.self).joined(separator: " · ") }

    public var id: UUID { routine.id }
    public var name: String { routine.name }
}

/// The session a training plan has next, as shown at the top of Train.
public struct UpNextRow: Hashable, Sendable {
    public let routine: Routine
    /// "Upper A"
    public let title: String
    /// "Strength · week 2 of 6"
    public let detail: String
    /// "Bench Press, Row"
    public let exerciseList: String
    /// "This week: 1 of 3 sessions"
    public let weekProgress: String?
}

/// The saved routines (issue #15), and the next session of the training plan (issue #34). Starting one is done by
/// `WorkoutModel.start(_:)`.
@MainActor
@Observable
public final class RoutinesModel {
    public private(set) var routines: [Routine] = []
    public private(set) var catalog: [Exercise] = []
    private enum Failure {
        case load, changePlan, delete, save
    }

    private var failure: Failure?
    public var canRetryLoad: Bool { failure == .load }

    public var errorMessage: String? {
        switch failure {
        case .load: L10n.text("Could not load your routines.")
        case .changePlan: L10n.text("Could not change the plan. Try again.")
        case .delete: L10n.text("Could not delete the routine.")
        case .save: L10n.text("Could not save the routine.")
        case nil: nil
        }
    }
    /// The plan's next session; `nil` without a plan running today.
    public private(set) var upNext: UpNextRow?
    /// Proposed changes to the running block (missed sessions, a break, an illness).
    public private(set) var planChecks: [PlanCheckRow] = []
    public private(set) var returnAfterBreakDays: Int?
    /// The routines grouped: the ones in use now first, then later blocks, then the rest by recency.
    public private(set) var sections: [RoutineSection] = []

    private let repository: any RoutineRepository
    private let exerciseRepository: any ExerciseRepository
    private let backup: (any BackupService)?
    private let profiles: (any ProfileRepository)?
    private let workouts: (any WorkoutRepository)?
    private let checkIns: (any CheckInRepository)?
    private let readiness: (@Sendable (Date, AthleteProfile) async -> Readiness?)?
    private let training: TrainingRecordLoader?
    private let format: Format
    private let calendar: Calendar
    private let clock: @Sendable () -> Date

    /// - Parameters:
    ///   - profiles: where the plan's blocks are (`AthleteProfile.declaredBlocks`).
    ///   - workouts: past sessions, to know which routine of the block comes next.
    ///   - checkIns: recent check-ins, to notice an illness.
    ///   - readiness: today's assessment, the one Today shows (`TrainingServices`); nil or a nil answer, as when no
    ///     reading is available, adds no recovery proposal.
    public init(
        routines: any RoutineRepository,
        exercises: any ExerciseRepository,
        backup: (any BackupService)? = nil,
        profiles: (any ProfileRepository)? = nil,
        workouts: (any WorkoutRepository)? = nil,
        checkIns: (any CheckInRepository)? = nil,
        readiness: (@Sendable (Date, AthleteProfile) async -> Readiness?)? = nil,
        training: TrainingRecordLoader? = nil,
        format: Format = Format(),
        calendar: Calendar = .current,
        clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        repository = routines
        exerciseRepository = exercises
        self.backup = backup
        self.profiles = profiles
        self.workouts = workouts
        self.checkIns = checkIns
        self.readiness = readiness
        self.training = training
        self.format = format
        self.calendar = calendar
        self.clock = clock
    }

    // MARK: Screen state

    public var rows: [RoutineRow] {
        let names = exerciseNames
        return routines.map { row($0, names: names) }
    }

    private func row(
        _ routine: Routine, names: [UUID: String], isNext: Bool = false, lastDone: String? = nil
    ) -> RoutineRow {
        RoutineRow(
            routine: routine,
            exerciseList: routine.exerciseIDs.compactMap { names[$0] }.joined(separator: ", "),
            focus: routine.focus?.displayName,
            isNext: isNext,
            lastDone: lastDone
        )
    }

    public var showsEmptyHint: Bool { routines.isEmpty && errorMessage == nil }

    var exerciseNames: [UUID: String] {
        Exercise.displayNames(catalog)
    }

    public func newEditor() -> RoutineEditorModel {
        RoutineEditorModel(list: self, routine: nil)
    }

    /// The editor for a routine, or `nil` if it no longer exists.
    public func editor(for routineID: UUID) -> RoutineEditorModel? {
        routines.first { $0.id == routineID }.map { RoutineEditorModel(list: self, routine: $0) }
    }

    func newExercise(named name: String) -> NewExerciseModel {
        NewExerciseModel(name: name, catalog: catalog, repository: exerciseRepository)
    }

    func didCreate(_ exercise: Exercise) {
        if !catalog.contains(where: { $0.id == exercise.id }) { catalog.append(exercise) }
    }

    func reviewOrder(_ routine: Routine, earlierWorkCanMove: Bool) async -> PriorityExerciseOrder.Proposal? {
        await RoutineOrderReview.assess(routine: routine, profiles: profiles, earlierWorkCanMove: earlierWorkCanMove)
    }

    func isCurrent(_ routine: Routine) async -> Bool {
        guard let saved = try? await repository.allRoutines() else { return false }
        return saved.first { $0.id == routine.id } == routine
    }

    // MARK: Intents

    public func load() async {
        do {
            catalog = try await exerciseRepository.allExercises()
            routines = try await repository.allRoutines()
            failure = nil
        } catch {
            failure = .load
        }
        await loadUpNext()
    }

    /// Accepts a proposed change: the plan in the profile is updated and the follow-up recomputed.
    public func accept(_ check: PlanCheckRow) async {
        guard check.adjustment.changesThePlan, let profiles else { return }
        do {
            var profile = try await profiles.profile()
            profile.declaredBlocks = PlanReviewer.applying(
                check.adjustment, to: check.block, in: profile.declaredBlocks, calendar: calendar
            )
            try await profiles.save(profile)
        } catch {
            failure = .changePlan
            return
        }
        await backup?.backUpIfConfigured(now: clock())
        await loadUpNext()
    }

    /// How far back sessions are read: when each routine was last done, and a break before the block.
    static let historyDays = 365

    /// The plan's next session and its follow-up. Best effort: without a profile or sessions there is simply
    /// nothing up next.
    private func loadUpNext() async {
        returnAfterBreakDays = nil
        let now = clock()
        let today = CalendarDay(now, calendar: calendar)
        let profile = try? await profiles?.profile()
        let snapshot = await training?.load(now: now, profile: profile, calendar: calendar)
        let history = today.adding(days: -Self.historyDays, calendar: calendar)
        let earliest = min(profile?.declaredBlocks.map(\.start).min() ?? today, history)
        let sessions: [StrengthSession]
        if let snapshot {
            sessions = snapshot.record.sessions
        } else {
            sessions = (try? await workouts?.sessions(from: earliest.startDate(in: calendar), to: now)) ?? []
        }
        guard let profile else {
            upNext = nil
            planChecks = []
            sections = makeSections(blocks: [], sessions: sessions, now: now)
            return
        }
        let recentCheckIns = (try? await checkIns?.checkIns(in: today.adding(days: -1, calendar: calendar)...today))
            ?? []
        let planned = PlanSchedule.next(
            blocks: profile.declaredBlocks, routines: routines, sessions: sessions, today: today, calendar: calendar
        )
        // A session of the block is due when today has none of its routines done yet.
        let dueRoutine = planned.flatMap { planned -> Routine? in
            let done = sessions.contains { session in
                session.startedAt >= calendar.startOfDay(for: now) && session.startedAt <= now
                    && session.routineID.map(planned.block.routineIDs.contains) ?? false
            }
            return done ? nil : planned.routine
        }
        let assessment: Readiness?
        if dueRoutine == nil {
            assessment = nil
        } else if let snapshot {
            assessment = snapshot.assessment(profile: profile, now: now, calendar: calendar).readiness
        } else {
            assessment = await readiness?(now, profile)
        }
        let review = PlanReviewer.review(
            blocks: profile.declaredBlocks, sessions: sessions, checkIns: recentCheckIns, today: today,
            readiness: assessment, sessionDue: dueRoutine != nil, calendar: calendar
        )
        let planToday = dueRoutine.flatMap { routine in
            assessment.map { PlanToday(session: routine.name, readiness: $0) }
        }
        planChecks = review.map {
            PlanFollowUpText.rows(
                $0, today: planToday, format: format, routines: routines,
                exercises: Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first }),
                exerciseSettings: snapshot?.settingsFailed == false ? snapshot?.record.settings : nil
            )
        } ?? []
        let record = snapshot?.record ?? TrainingRecord(
            sessions: sessions, exercises: catalog, settings: [:], routines: routines,
                                    runs: [], checkIns: recentCheckIns)
        returnAfterBreakDays = StrengthReturnOption.daysOff(record: record, profile: profile, today: today,
                                                           calendar: calendar)
        upNext = planned.map { planned in
            let block = planned.block.name ?? planned.block.focus.displayName
            let detail = planned.totalWeeks.map { L10n.format("{1} · week {2} of {3}", block, planned.week, $0) }
                ?? L10n.format("{1} · week {2}", block, planned.week)
            let names = exerciseNames
            return UpNextRow(
                routine: planned.routine,
                title: planned.routine.name,
                detail: detail,
                exerciseList: planned.routine.exerciseIDs.compactMap { names[$0] }.joined(separator: ", "),
                weekProgress: review.flatMap(PlanFollowUpText.weekProgress)
            )
        }
        sections = makeSections(
            blocks: profile.declaredBlocks, sessions: sessions, now: now, planNext: upNext?.routine.id,
            planDetail: upNext?.detail
        )
    }

    private func makeSections(
        blocks: [TrainingBlock], sessions: [StrengthSession], now: Date, planNext: UUID? = nil,
        planDetail: String? = nil
    ) -> [RoutineSection] {
        let names = exerciseNames
        let input = RoutineSections.Input(
            routines: routines, blocks: blocks, sessions: sessions.filter { $0.startedAt <= now },
            planNext: planNext, planDetail: planDetail, today: CalendarDay(now, calendar: calendar), now: now
        )
        return RoutineSections.make(
            input,
            row: { routine, isNext, lastDone in
                self.row(routine, names: names, isNext: isNext, lastDone: lastDone)
            },
            format: format, calendar: calendar
        )
    }

    public func delete(_ routineID: UUID) async {
        do {
            try await repository.deleteRoutine(id: routineID)
            routines.removeAll { $0.id == routineID }
            sections = sections.compactMap { section in
                let rows = section.rows.filter { $0.id != routineID }
                return rows.isEmpty ? nil : RoutineSection(
                    id: section.id, kind: section.kind, title: section.title, detail: section.detail, rows: rows,
                    startsCollapsed: section.startsCollapsed
                )
            }
            await backup?.backUpIfConfigured(now: clock())
        } catch {
            failure = .delete
        }
    }

    /// Saves a routine and refreshes the list. Returns false on failure.
    func save(_ routine: Routine) async -> Bool {
        do {
            try await repository.save(routine)
        } catch {
            failure = .save
            return false
        }
        await load()
        await backup?.backUpIfConfigured(now: clock())
        return true
    }
}

/// An exercise in the routine being edited.
public struct RoutineExerciseRow: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let name: String
}

/// Create or edit a routine. Nothing is stored until `save()`.
@MainActor
@Observable
public final class RoutineEditorModel: Identifiable {
    public let id: UUID
    public var name: String
    /// `nil` = automatic.
    public var focus: TrainingFocus?
    public private(set) var exerciseIDs: [UUID]
    /// Kept as they are: the editor does not change sets and reps (they come from a plan).
    private let prescriptions: [RoutinePrescription]
    private let kind: Routine.Kind?
    private let holds: [RoutineHold]

    public let focusOptions: [Option<TrainingFocus>] = Option.trainingFocuses
    public let isNew: Bool

    private let list: RoutinesModel
    private let original: Routine?
    public var earlierWorkCanMove = false {
        didSet { orderProposal = nil }
    }
    public private(set) var orderProposal: PriorityExerciseOrder.Proposal?
    public private(set) var orderMessage: String?
    private var appliedOrder = false

    private var draft: Routine {
        Routine(id: id, name: trimmedName, focus: focus, exerciseIDs: exerciseIDs,
                prescriptions: prescriptions, kind: kind, holds: holds)
    }

    public var orderReason: String? {
        guard let proposal = orderProposal else { return nil }
        let names = list.exerciseNames
        let lifts = proposal.priorityIDs.compactMap { names[$0] }.joined(separator: ", ")
        return L10n.format(
            "{1}: strength priority. Earlier placement may help strength gains here (moderate evidence).",
            lifts
        )
    }

    public var proposedOrderRows: [RoutineExerciseRow] {
        let names = list.exerciseNames
        return (orderProposal?.proposed.exerciseIDs ?? []).map {
            RoutineExerciseRow(id: $0, name: names[$0] ?? "")
        }
    }

    public func reviewOrder() async {
        let snapshot = draft
        let proposal = await list.reviewOrder(snapshot, earlierWorkCanMove: earlierWorkCanMove)
        guard draft == snapshot, earlierWorkCanMove else { return }
        orderProposal = proposal
        orderMessage = proposal == nil ? L10n.text("No order change suggested for the current goal and routine.") : nil
    }

    public func declineOrder() {
        orderProposal = nil
        orderMessage = nil
        earlierWorkCanMove = false
    }

    /// Confirmation changes only the draft; the existing Save action persists it.
    public func applyOrder() {
        guard earlierWorkCanMove, let proposal = orderProposal, proposal.original == draft else {
            orderProposal = nil
            return
        }
        exerciseIDs = proposal.proposed.exerciseIDs
        appliedOrder = true
        orderProposal = nil
        orderMessage = L10n.text("Order applied to the draft. Save to keep it.")
    }

    init(list: RoutinesModel, routine: Routine?) {
        self.list = list
        original = routine
        isNew = routine == nil
        id = routine?.id ?? UUID()
        name = routine?.name ?? ""
        focus = routine?.focus
        prescriptions = routine?.prescriptions ?? []
        kind = routine?.kind
        holds = routine?.holds ?? []
        // Exercises that no longer exist can't be shown or trained, so they leave the routine on save.
        let known = Set(list.catalog.map(\.id))
        exerciseIDs = routine?.exerciseIDs.filter { known.contains($0) } ?? []
    }

    // MARK: Screen state

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    public var title: String { isNew ? L10n.text("New routine") : L10n.text("Edit routine") }

    public var canSave: Bool { !trimmedName.isEmpty && !exerciseIDs.isEmpty }

    public var errorMessage: String? { list.errorMessage }

    public var exerciseRows: [RoutineExerciseRow] {
        let names = list.exerciseNames
        return exerciseIDs.map { RoutineExerciseRow(id: $0, name: names[$0] ?? "") }
    }

    /// Exercises not in the routine yet.
    public var exerciseChoices: [ExerciseChoice] {
        let added = Set(exerciseIDs)
        return Exercise.byDisplayName(list.catalog.filter { !added.contains($0.id) }).map(ExerciseChoice.init)
    }

    // MARK: Intents

    /// Refreshes the exercises on offer (some may have been created meanwhile).
    public func reloadCatalog() async { await list.load() }

    /// The form to create an exercise the picker did not find, named as typed in its search.
    public func newExercise(named name: String) -> NewExerciseModel {
        list.newExercise(named: name)
    }

    /// Adds an exercise just created with `newExercise(named:)` to the catalog and the routine.
    public func addCreated(_ exercise: Exercise) {
        list.didCreate(exercise)
        addExercise(id: exercise.id)
    }

    public func addExercise(id exerciseID: UUID) {
        guard !exerciseIDs.contains(exerciseID), list.catalog.contains(where: { $0.id == exerciseID }) else { return }
        declineOrder()
        exerciseIDs.append(exerciseID)
    }

    public func removeExercises(at offsets: IndexSet) {
        declineOrder()
        exerciseIDs = exerciseIDs.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
    }

    /// Moves rows as a list's reorder does: `destination` is an offset in the list before the move.
    public func moveExercises(from source: IndexSet, to destination: Int) {
        guard source.allSatisfy({ exerciseIDs.indices.contains($0) }),
              (0...exerciseIDs.count).contains(destination) else { return }
        declineOrder()
        let moved = source.map { exerciseIDs[$0] }
        var remaining = exerciseIDs.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        remaining.insert(contentsOf: moved, at: destination - source.count(in: 0..<destination))
        exerciseIDs = remaining
    }

    /// Saves the routine. Returns true when the screen can close.
    public func save() async -> Bool {
        guard canSave else { return false }
        if appliedOrder, let original, !(await list.isCurrent(original)) {
            orderMessage = L10n.text("The routine changed elsewhere. Reopen it before saving this order.")
            return false
        }
        return await list.save(draft)
    }
}
