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
    public private(set) var calendarStrengthProgress: String?
    public private(set) var upNext: UpNextRow?
    /// Proposed changes to the running block (missed sessions, a break, an illness).
    public private(set) var planChecks: [PlanCheckRow] = []
    public private(set) var returnAfterBreakDays: Int?
    public private(set) var historyUnavailable = false
    public var historyMessage: String? {
        historyUnavailable ? L10n.text("Strength history unavailable") : nil
    }
    /// The routines grouped: the ones in use now first, then later blocks, then the rest by recency.
    public private(set) var sections: [RoutineSection] = []

    @ObservationIgnored private var loadVersion = 0
    private let diagnostics: any DiagnosticSink
    private let repository: any RoutineRepository
    private let exerciseRepository: any ExerciseRepository
    private let backup: (any BackupService)?
    private let profiles: (any ProfileRepository)?
    var pairPriorities: Set<UUID> = []
    var pairSettings: [UUID: ProgressionSettings] = [:]
    var pairContextKnown = false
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
        clock: @escaping @Sendable () -> Date = { Date() },
        diagnostics: any DiagnosticSink = DiscardingDiagnosticJournal()
    ) {
        self.diagnostics = diagnostics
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

    enum CurrentCheck { case current, changed, unavailable, cancelled }

    func checkCurrent(_ routine: Routine) async -> CurrentCheck {
        let attempt = DiagnosticAttempt(.routineLoad, sink: diagnostics)
        do {
            let saved = try await repository.allRoutines()
            let current = saved.first { $0.id == routine.id } == routine
            await attempt.finish(current ? .succeeded : .failed(reason: .conflict))
            return current ? .current : .changed
        } catch {
            if error is CancellationError {
                await attempt.finish(.cancelled)
                return .cancelled
            }
            await attempt.finish(.failed(reason: .persistence))
            return .unavailable
        }
    }

    // MARK: Intents

    public func load() async {
        let attempt = DiagnosticAttempt(.routineLoad, sink: diagnostics)
        loadVersion += 1
        let version = loadVersion
        do {
            let exercises = try await exerciseRepository.allExercises()
            let saved = try await repository.allRoutines()
            guard version == loadVersion else {
                await attempt.finish(.cancelled)
                return
            }
            catalog = exercises
            routines = saved
            failure = nil
            await attempt.finish(.succeeded)
        } catch {
            let cancelled = error is CancellationError || version != loadVersion
            await attempt.finish(cancelled ? .cancelled : .failed(reason: .persistence))
            guard version == loadVersion else { return }
            failure = .load
        }
        await loadUpNext(version: version)
    }

    /// Accepts a proposed change: the plan in the profile is updated and the follow-up recomputed.
    public func accept(_ check: PlanCheckRow) async {
        guard check.adjustment.changesThePlan, let profiles else { return }
        let attempt = DiagnosticAttempt(.planSave, sink: diagnostics)
        do {
            try await profiles.updateProfile { [calendar] profile in
                profile.declaredBlocks = PlanReviewer.applying(
                    check.adjustment, to: check.block, in: profile.declaredBlocks, calendar: calendar
                )
            }
            await attempt.finish(.succeeded)
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            failure = .changePlan
            return
        }
        await backup?.backUpIfConfigured(now: clock())
        await load()
    }

    /// How far back sessions are read: when each routine was last done, and a break before the block.
    static let historyDays = 365

    /// The plan's next session and its follow-up. Best effort: without a profile or sessions there is simply
    /// nothing up next.
    private func loadUpNext(version: Int) async {
        returnAfterBreakDays = nil
        let now = clock()
        let today = CalendarDay(now, calendar: calendar)
        let profile = try? await profiles?.profile()
        let snapshot = await training?.load(now: now, profile: profile, calendar: calendar)
        guard version == loadVersion else { return }
        updatePairContext(profile: profile, snapshot: snapshot)
        let history = today.adding(days: -Self.historyDays, calendar: calendar)
        let earliest = min(profile?.declaredBlocks.map(\.start).min() ?? today, history)
        let sessions: [StrengthSession]
        let sessionsAvailable: Bool
        let sessionsFailed: Bool
        if let snapshot {
            sessions = snapshot.record.sessions
            sessionsAvailable = snapshot.sessionsConfigured && !snapshot.sessionsFailed
            sessionsFailed = snapshot.sessionsFailed
        } else {
            do {
                sessions = try await workouts?.completeSessions(from: earliest.startDate(in: calendar), to: now) ?? []
                sessionsAvailable = workouts != nil
                sessionsFailed = false
            } catch {
                sessions = []
                sessionsAvailable = false
                sessionsFailed = true
            }
        }
        guard version == loadVersion else { return }
        historyUnavailable = sessionsFailed
        guard let profile else {
            calendarStrengthProgress = nil
            upNext = nil
            planChecks = []
            sections = makeSections(blocks: [], sessions: sessions, now: now, sessionsAvailable: sessionsAvailable)
            return
        }
        calendarStrengthProgress = sessionsAvailable || sessionsFailed
            ? weeklyStrength(profile: profile, sessions: sessions, available: sessionsAvailable, now: now) : nil
        guard sessionsAvailable else {
            upNext = nil
            planChecks = []
            sections = makeSections(blocks: profile.declaredBlocks, sessions: [], now: now,
                                    profile: profile, sessionsAvailable: false)
            return
        }
        let context = GuidanceContext(profile: profile, snapshot: snapshot, sessions: sessions, now: now, today: today)
        await updateGuidance(context, version: version)
    }

    private func updateGuidance(_ context: GuidanceContext, version: Int) async {
        let profile = context.profile
        let snapshot = context.snapshot
        let sessions = context.sessions
        let now = context.now
        let today = context.today
        let recentCheckIns = await recentCheckIns(snapshot, today: today)
        guard version == loadVersion else { return }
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
            let daily = snapshot.assessment(profile: profile, now: now, calendar: calendar)
            assessment = daily.checkInAvailability == .unavailable ? nil : daily.readiness
        } else {
            assessment = await readiness?(now, profile)
        }
        guard version == loadVersion else { return }
        publishGuidance(context, recentCheckIns: recentCheckIns, planned: planned, dueRoutine: dueRoutine,
                        assessment: assessment)
    }

    /// Yesterday's and today's answers, from the snapshot the readiness light reads so both see the same ones (#890).
    /// Without a loader the model reads them itself.
    private func recentCheckIns(_ snapshot: TrainingRecordLoader.Snapshot?, today: CalendarDay) async -> [CheckIn] {
        let range = today.adding(days: -1, calendar: calendar)...today
        if let snapshot { return snapshot.allCheckIns.filter { range.contains($0.day) } }
        return (try? await checkIns?.checkIns(in: range)) ?? []
    }

    private struct GuidanceContext {
        let profile: AthleteProfile
        let snapshot: TrainingRecordLoader.Snapshot?
        let sessions: [StrengthSession]
        let now: Date
        let today: CalendarDay
    }

    private func publishGuidance(
        _ context: GuidanceContext, recentCheckIns: [CheckIn], planned: PlannedSession?,
        dueRoutine: Routine?, assessment: Readiness?
    ) {
        let profile = context.profile
        let snapshot = context.snapshot
        let sessions = context.sessions
        let now = context.now
        let today = context.today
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
                exerciseSettings: snapshot?.settingsFailed == false ? snapshot?.record.settings : nil,
                evaluationDay: today, maintenance: profile.strengthMaintenance, calendar: calendar
            )
        } ?? []
        let record = snapshot?.record ?? TrainingRecord(
            sessions: sessions, exercises: catalog, settings: [:], routines: routines,
                                    runs: [], checkIns: recentCheckIns)
        returnAfterBreakDays = StrengthReturnOption.daysOff(record: record, profile: profile, today: today,
                                                           calendar: calendar)
        upNext = planned.map { planned in
            let names = exerciseNames
            return UpNextRow(
                routine: planned.routine,
                title: planned.routine.name,
                detail: blockWeekDetail(planned, blocks: profile.declaredBlocks),
                exerciseList: planned.routine.exerciseIDs.compactMap { names[$0] }.joined(separator: ", "),
                weekProgress: calendarStrengthProgress
            )
        }
        sections = makeSections(
            blocks: profile.declaredBlocks, sessions: sessions, now: now, planNext: upNext?.routine.id,
            planDetail: upNext?.detail, profile: profile
        )
    }

    private func updatePairContext(profile: AthleteProfile?, snapshot: TrainingRecordLoader.Snapshot?) {
        pairPriorities = profile?.goal?.kind == .strength ? Set(profile?.goal?.priorityLifts ?? []) : []
        pairSettings = snapshot?.record.settings ?? [:]
        pairContextKnown = (profiles == nil || profile != nil) && snapshot?.settingsFailed != true
    }

    private func weeklyStrength(
        profile: AthleteProfile, sessions: [StrengthSession], available sessionsAvailable: Bool, now: Date
    ) -> String? {
        let today = CalendarDay(now, calendar: calendar)
        let currentBlock = PlanSchedule.runningBlock(profile.declaredBlocks, today: today, calendar: calendar)
        let goal = profile.goal.flatMap { $0.kind == .hybrid ? $0 : nil }
        let calendarProgress = StrengthPlanningAssessment.calendar(
            .init(
                strength: goal?.scheduledStrength ?? [], sessions: sessions, currentBlock: currentBlock,
                blockPeriodEnd: currentBlock.flatMap {
                    PlanSchedule.effectiveEnd(of: $0, among: profile.declaredBlocks, calendar: calendar)
                }
            ),
            now: now, sessionsAvailable: sessionsAvailable, calendar: calendar
        )
        return PlanFollowUpText.weekProgress(calendarProgress)
    }

    private func blockWeekDetail(_ planned: PlannedSession, blocks: [TrainingBlock]) -> String {
        let block = planned.block.name ?? planned.block.focus.displayName
        let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
            .day().month(.abbreviated).year()
        let start = planned.block.start.adding(days: (planned.week - 1) * 7, calendar: calendar)
        let lastDay = PlanSchedule.effectiveEnd(of: planned.block, among: blocks, calendar: calendar)
            ?? planned.block.end(calendar: calendar)?.adding(days: -1, calendar: calendar)
            ?? start.adding(days: 6, calendar: calendar)
        let end = min(start.adding(days: 6, calendar: calendar), lastDay)
        let firstDate = start.startDate(in: calendar).formatted(style)
        let lastDate = end.startDate(in: calendar).formatted(style)
        let range = L10n.format("{1}–{2}", firstDate, lastDate)
        return planned.totalWeeks.map {
            L10n.format("{1} · week {2} of {3} · {4}", block, planned.week, $0, range)
        } ?? L10n.format("{1} · week {2} · {3}", block, planned.week, range)
    }

    private func makeSections(
        blocks: [TrainingBlock], sessions: [StrengthSession], now: Date, planNext: UUID? = nil,
        planDetail: String? = nil, profile: AthleteProfile? = nil, sessionsAvailable: Bool = true
    ) -> [RoutineSection] {
        let names = exerciseNames
        let input = RoutineSections.Input(
            routines: routines, blocks: blocks, sessions: sessions.filter { $0.startedAt <= now },
            sessionsAvailable: sessionsAvailable,
            inferredRotation: StrengthPlanningAssessment.InferredRotation.next(
                in: TrainingRecord(
                    sessions: sessions, exercises: catalog, settings: [:], routines: routines, runs: []
                ), adjustments: profile?.rotationAdjustments ?? [], now: now,
                sessionsAvailable: sessionsAvailable, calendar: calendar
            ),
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
        let attempt = DiagnosticAttempt(.routineDelete, sink: diagnostics)
        do {
            try await repository.deleteRoutine(id: routineID)
            await attempt.finish(.succeeded)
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
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            failure = .delete
        }
    }

    /// Saves a routine and refreshes the list. Returns false on failure.
    func save(_ routine: Routine) async -> Bool {
        let attempt = DiagnosticAttempt(.routineSave, sink: diagnostics)
        do {
            try await repository.save(routine)
            await attempt.finish(.succeeded)
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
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
