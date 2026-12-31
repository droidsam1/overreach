import Analytics
import Domain
import Foundation
import Observation
import PresentationKit
import TrainingServices

/// Goal, current block, next-block advice, balance findings and the plan for the coming months (ADR-0013).
@MainActor
@Observable
public final class PlanModel {
    public internal(set) var savedChangeCount = 0
    public internal(set) var profile = AthleteProfile()
    public private(set) var currentBlock: TrainingBlock?
    public private(set) var suggestion: BlockSuggestion?
    public private(set) var plan: [PlannedBlock] = []
    public private(set) var findings: [BalanceFinding] = []
    public private(set) var exerciseNames: [UUID: String] = [:]
    public private(set) var catalog: [Exercise] = []
    public internal(set) var errorMessage: String?
    /// True while the history is being analysed (off the main actor).
    public private(set) var isAnalysing = false
    var dismissedInterruptions: Set<String> = []
    public private(set) var importedPlanProgress: [ImportedPlanProgressRow] = []
    public private(set) var skillGoalRows: [SkillGoalRow] = []
    public internal(set) var isReviewingDeload = false
    public private(set) var weekReplanDetails: WeekReplanDetails?
    public internal(set) var postMarathonReturnReview: PostMarathonReturnReview?
    var activeLoad = UUID()
    private var analysisOutcome: DiagnosticOutcome = .partial
    public var canUndoWeekReplan: Bool { profile.weekReplanUndo?.applies(to: profile.goal) == true }
    public var canUndoPostMarathonReturn: Bool {
        profile.postMarathonReturnUndo?.applies(to: profile.goal) == true
    }
    var deloads: [DetectedDeload] = []
    var recentDeloadQuestions: [DetectedDeload] = []
    var weeksSinceDeload: Int?
    var lastRecoveryKind: LastRecovery.Kind?
    var stalledLifts: [StalledLift] = []
    /// Recorded runs read for the analysis, for the single-session ceiling of dated runs.
    private(set) var recentRuns: [RunActivity] = []
    private(set) var recentRunningTracks: [String: RunningTrack] = [:]
    private(set) var recentRunHistoryComplete = false
    private(set) var recentCardio: [CardioActivity] = []
    /// Lifts whose next step was applied on this screen; their stall stays until new sessions show progress.
    var changedLifts: Set<UUID> = []
    public internal(set) var isApplyingLiftChange = false
    /// Completed and in-progress strength sessions of the last eight days, for this week's progress.
    private(set) var weekSessions: [StrengthSession] = []
    private(set) var calendarSessions: [StrengthSession] = []
    var calendarWeekRead: CalendarWeekRead?
    var calendarWeekReadID = UUID()
    public private(set) var calendarReadRevision = UUID()
    var weekSessionsAvailable = false
    var blockStrengthCandidate: PendingBlockStrength?
    var pendingRotationName: String?
    private(set) var strengthRecordedDays: Set<CalendarDay> = []
    public internal(set) var muscleBalanceRows: [MuscleBalanceRow] = []
    var balanceDismissalScope: String?
    let dismissals: MuscleBalanceDismissals

    public var specializationOptions: [Option<MuscleGroup>] {
        guard currentBlock?.isDeclared == true else { return [] }
        return MuscleGroup.allCases.filter { !$0.isLegacyAggregate && $0 != .core && $0 != .forearms }
            .map { Option(value: $0, name: $0.displayName) }
    }

    public var specializedMuscles: Set<MuscleGroup> { currentBlock?.specializedMuscles ?? [] }

    // Editable state of the screen.
    /// Whether the goal has a target date. Change it with `setHasTargetDate(_:)`.
    public private(set) var hasTargetDate = false
    /// The target date shown in the date picker (kept when the toggle is off). Change it with `setTargetDate(_:)`.
    public private(set) var targetDate: Date
    /// Focus and length of a block the user is about to declare.
    public var newBlockFocus: TrainingFocus = .hypertrophy
    public var newBlockWeeks = 6
    public let newBlockWeeksRange = 1...16
    /// Text typed in the priority-lift search.
    public var priorityLiftSearch = ""
    public var runningDraft: RunningPlanDraft
    public internal(set) var isSavingProfile = false
    public var isSavingRunningPain: Bool { isSavingProfile }
    var availableRoutines: [Routine] = []

    let diagnostics: any DiagnosticSink
    let profiles: any ProfileRepository
    var dayTraining = DayTraining()
    let workouts: any WorkoutRepository
    let exercises: any ExerciseRepository
    let progression: any ProgressionSettingsRepository
    let routines: (any RoutineRepository)?
    let clock: @Sendable () -> Date
    let calendar: Calendar
    let runSources: [any MetricsSource]
    let activityMatchChoices: @MainActor () -> ActivityMatchChoices
    private let runningTrack: @Sendable (RunActivity) async -> RunningTrack?
    let recordedStrength: (any RecordedStrengthSource)?
    let weekReplanLoader: TrainingRecordLoader?
    let adherenceCheckIns: (any CheckInRepository)?
    let runTemperature: @Sendable (RunActivity) async -> Double?
    let runEnvironmentalAssessment: @Sendable (RunActivity) async -> RunEnvironmentalAssessment?
    var efficiencyReading: RunningEfficiencyReading?

    public init(
        profiles: any ProfileRepository,
        workouts: any WorkoutRepository,
        exercises: any ExerciseRepository,
        progression: any ProgressionSettingsRepository,
        routines: (any RoutineRepository)? = nil,
        clock: @escaping @Sendable () -> Date = { Date() },
        calendar: Calendar = .current, runSources: [any MetricsSource] = [],
        recordedStrength: (any RecordedStrengthSource)? = nil,
        activityMatchChoices: @escaping @MainActor () -> ActivityMatchChoices = { .init() },
        balanceDismissals: MuscleBalanceDismissals = .init(),
        weekReplanLoader: TrainingRecordLoader? = nil, adherenceCheckIns: (any CheckInRepository)? = nil,
        runTemperature: @escaping @Sendable (RunActivity) async -> Double? = { _ in nil },
        runEnvironmentalAssessment: @escaping @Sendable (RunActivity) async -> RunEnvironmentalAssessment? =
            { _ in nil },
        runningTrack: @escaping @Sendable (RunActivity) async -> RunningTrack? = { _ in nil },
        diagnostics: any DiagnosticSink = DiscardingDiagnosticJournal()
    ) {
        self.diagnostics = diagnostics
        self.profiles = profiles
        self.workouts = workouts
        self.exercises = exercises
        self.progression = progression
        self.clock = clock
        self.calendar = calendar
        self.routines = routines
        self.runSources = runSources
        self.activityMatchChoices = activityMatchChoices
        self.runningTrack = runningTrack
        self.recordedStrength = recordedStrength
        self.dismissals = balanceDismissals
        self.weekReplanLoader = weekReplanLoader
        self.adherenceCheckIns = adherenceCheckIns
        self.runTemperature = runTemperature
        self.runEnvironmentalAssessment = runEnvironmentalAssessment
        targetDate = clock().addingTimeInterval(Self.defaultTargetWeeks * 7 * 86_400)
        runningDraft = RunningPlanDraft(goal: nil)
    }

    var now: Date { clock() }

    public func maintenanceEditor() -> MaintenanceModel? {
        guard let routines else { return nil }
        return MaintenanceModel(
            planning: MaintenancePlanning(profiles: profiles, routines: routines,
                                          exercises: exercises, progression: progression),
            profiles: profiles, now: now, calendar: calendar, diagnostics: diagnostics
        )
    }

    /// Default distance of a new target date.
    static let defaultTargetWeeks: Double = 16

    public var goalKind: TrainingGoal.Kind { profile.goal?.kind ?? .general }

    // MARK: Screen state

    public let goalOptions: [Option<TrainingGoal.Kind>] = TrainingGoal.Kind.allCases.map {
        Option(value: $0, name: $0.displayName)
    }
    public let focusOptions: [Option<TrainingFocus>] = Option.trainingFocuses
    public let runningSessionOptions = PlannedRun.Purpose.allCases.map { Option(value: $0, name: $0.displayName) }
    public let runningIntensityOptions = PlannedRun.IntensityBasis.allCases.map {
        Option(value: $0, name: $0.displayName)
    }
    public let racePriorityOptions = PlannedRun.RacePriority.allCases.map { Option(value: $0, name: $0.displayName) }
    public let priorityOptions = DisciplinePriority.allCases.map { Option(value: $0, name: $0.displayName) }
    public var disciplinePriority: DisciplinePriority { profile.goal?.effectivePriority ?? .balanced }
    /// Only a hybrid goal has two disciplines to rank.
    public var showsDisciplinePriority: Bool { goalKind == .hybrid }
    public var showsRunningPlan: Bool { goalKind == .hybrid }
    public var showsHybridCalendar: Bool { showsRunningPlan }
    public var showsRunningCalendar: Bool { showsHybridCalendar && profile.goal?.running != nil }
    public var runningGoalSummary: String? { profile.goal?.running?.displayName() }
    public var runningGoalPace: String? {
        guard let pace = runningDraft.goal?.targetPaceSecondsPerKm else { return nil }
        return L10n.format("Goal pace {1} per km", Format().minutesAndSeconds(Int(pace.rounded())))
    }
    public var canSaveRunningPlan: Bool { runningDraft.isValid && !isSavingProfile && showsRunningPlan }

    public func load() async {
        calendarWeekRead = nil
        calendarWeekReadID = UUID()
        defer { calendarReadRevision = UUID() }
        let attempt = DiagnosticAttempt(.planLoad, sink: diagnostics)
        let load = UUID()
        activeLoad = load
        weekSessionsAvailable = false
        weekSessions = []
        calendarSessions = []
        recentRuns = []
        recentRunningTracks = [:]
        recentCardio = []
        recentRunHistoryComplete = false
        importedPlanProgress = []
        currentBlock = nil
        do {
            let loadedProfile = try await profiles.profile()
            guard activeLoad == load else {
                await attempt.finish(.cancelled)
                return
            }
            profile = loadedProfile
            let now = clock()
            currentBlock = declaredCalendarBlock(at: now)
            importedPlanProgress = ImportedPlanProgressRow.unavailableRows(profile, at: now, in: calendar)
            resetRunningPlanEditor()
            hasTargetDate = profile.goal?.targetDate != nil
            if let day = profile.goal?.targetDate { targetDate = day.startDate(in: calendar) }
            catalog = try await exercises.allExercises()
            exerciseNames = Exercise.displayNames(catalog)
            let day = CalendarDay(now, calendar: calendar)
            let start: Date = profile.countsBreaksAutomatically ? .distantPast
                : day.adding(days: -TrainingRecordLoader.historyDays, calendar: calendar).startDate(in: calendar)
            let firstPlanDay = profile.declaredBlocks.filter {
                $0.isDeclared && !$0.routineIDs.isEmpty && $0.start <= day
            }.map(\.start).min()
            let firstScheduledLift = profile.goal?.scheduledStrength.filter {
                $0.routineID != nil && $0.day <= day
            }.map(\.day).min()
            let planStart = [firstPlanDay, firstScheduledLift].compactMap { $0 }.min()?.startDate(in: calendar) ?? start
            let sessions: [StrengthSession]
            do {
                sessions = try await workouts.completeSessions(from: min(planStart, start), to: now)
            } catch {
                let (reading, _) = await SourceReader(sources: runSources).readPlanRuns(
                    from: start, to: now, choices: activityMatchChoices().runs
                )
                guard activeLoad == load else { throw CancellationError() }
                recentRuns = reading.activities
                recentRunHistoryComplete = reading.didRead && !reading.failed
                recentCardio = await readRecentCardio(from: start, to: now)
                guard activeLoad == load else { throw CancellationError() }
                throw error
            }
            guard activeLoad == load else { throw CancellationError() }
            errorMessage = nil
            if showsHybridCalendar { await loadCalendarRoutines() }
            guard activeLoad == load else { throw CancellationError() }
            await analyse(sessions: sessions, from: start, now: now)
            await loadPostMarathonReturn(now: now, profile: profile, load: load)
            await attempt.finish(activeLoad != load ? .cancelled : analysisOutcome)
        } catch {
            let cancelled = error is CancellationError || activeLoad != load
            await attempt.finish(cancelled ? .cancelled : .failed(reason: .persistence))
            guard activeLoad == load else { return }
            isAnalysing = false
            blockStrengthCandidate = nil
            weekReplanDetails = nil
            postMarathonReturnReview = nil
            muscleBalanceRows = []
            errorMessage = L10n.text("Could not load your plan.")
        }
    }

    // MARK: Actions

    public func resetRunningPlanEditor() {
        runningDraft = RunningPlanDraft(goal: profile.goal)
    }

    @discardableResult
    public func saveRunningPlan() async -> Bool {
        guard canSaveRunningPlan, profile.goal != nil else { return false }
        let running = runningDraft.goal
        return await saveGoal { $0.running = running }
    }

    public func setGoal(kind: TrainingGoal.Kind) async {
        guard kind != goalKind else { return }
        await saveGoal { $0.kind = kind }
    }

    public func setPriority(_ priority: DisciplinePriority) async {
        guard !isSavingProfile, priority != disciplinePriority else { return }
        await saveGoal { $0.priority = priority == .balanced ? nil : priority }
    }

    /// Turns the target date on (with the date shown in the picker) or off.
    public func setHasTargetDate(_ isOn: Bool) async {
        guard !isSavingProfile, isOn != hasTargetDate else { return }
        hasTargetDate = isOn
        await saveTargetDate(isOn ? targetDate : nil)
    }

    /// Picks a target date and turns it on.
    public func setTargetDate(_ date: Date) async {
        guard !isSavingProfile else { return }
        targetDate = date
        hasTargetDate = true
        await saveTargetDate(date)
    }

    private func saveTargetDate(_ date: Date?) async {
        let day = date.map { CalendarDay($0, calendar: calendar) }
        await saveGoal { $0.targetDate = day }
    }

    public func togglePriorityLift(_ exerciseID: UUID) async {
        let isPriority = profile.goal?.priorityLifts.contains(exerciseID) == true
        await saveGoal { goal in
            goal.priorityLifts.removeAll { $0 == exerciseID }
            if !isPriority { goal.priorityLifts.append(exerciseID) }
        }
    }

    /// Declares the block chosen in `newBlockFocus` / `newBlockWeeks`, starting today.
    public func startNewBlock() async {
        let weeks = min(max(newBlockWeeks, newBlockWeeksRange.lowerBound), newBlockWeeksRange.upperBound)
        await startBlock(focus: newBlockFocus, weeks: weeks)
    }

    /// Declares a block starting today.
    public func startBlock(focus: TrainingFocus, weeks: Int) async {
        let block = TrainingBlock(
            focus: focus, start: CalendarDay(clock(), calendar: calendar), plannedWeeks: weeks, isDeclared: true
        )
        await persist { $0.declaredBlocks.append(block) }
    }

    // MARK: Private

    @discardableResult
    private func saveGoal(_ change: @escaping @Sendable (inout TrainingGoal) -> Void) async -> Bool {
        let kind = goalKind
        return await persist { stored in
            var goal = stored.goal ?? TrainingGoal(kind: kind)
            change(&goal)
            stored.goal = goal
        }
    }

    /// Applies `change` to the stored profile, which other screens may have written since this one read it.
    @discardableResult
    func persist(_ change: @escaping @Sendable (inout AthleteProfile) -> Void) async -> Bool {
        guard !isSavingProfile else { return false }
        isSavingProfile = true
        defer { isSavingProfile = false }
        let attempt = DiagnosticAttempt(.planSave, sink: diagnostics)
        do {
            try await profiles.updateProfile { change(&$0) }
            await attempt.finish(.succeeded)
            savedChangeCount += 1
            await load()
            return true
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            errorMessage = L10n.text("Could not save your plan. Try again.")
            return false
        }
    }

    /// Runs `PlanAnalysis` off the main actor: with years of history it is the heaviest work in the app.
    private func analyse(sessions: [StrengthSession], from start: Date, now: Date) async {
        let load = activeLoad
        isAnalysing = true
        defer {
            if activeLoad == load { isAnalysing = false }
        }
        let settingsRead = await analysisSettings()
        let settings = settingsRead.values
        let settingsLoaded = settingsRead.loaded
        var cancelled = settingsRead.cancelled
        let exercises = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let calendar = calendar
        let loadedRoutines: [Routine]?
        do { loadedRoutines = try await analysisRoutines() } catch {
            cancelled = cancelled || error is CancellationError || Task.isCancelled
            loadedRoutines = nil
        }
        let routines = loadedRoutines ?? []
        let (runReading, eligibleRuns) = await SourceReader(sources: runSources).readPlanRuns(
            from: start, to: now, choices: activityMatchChoices().runs
        )
        guard activeLoad == load else { return }
        let updated = await RunCompletionSync.reconcile(
            profile, runs: eligibleRuns, sessions: sessions, repository: profiles, now: now, calendar: calendar
        )
        guard activeLoad == load else { return }
        profile = updated
        let profile = profile
        let review = await weekReplanLoader?.weekReplan(
            profile: profile, now: now, sessions: sessions, runReading: runReading, eligibleRuns: eligibleRuns,
            routines: routines,
            exercises: catalog, calendar: calendar
        )
        var tracks: [String: RunningTrack] = [:]
        let oldestEffort = CalendarDay(now, calendar: calendar).adding(days: -42, calendar: calendar)
        for run in runReading.activities where CalendarDay(run.startedAt, calendar: calendar) >= oldestEffort {
            tracks[run.id] = await runningTrack(run)
        }
        guard activeLoad == load else { return }
        recentRunningTracks = tracks
        weekReplanDetails = review.map { WeekReplanDetails(review: $0, routines: routines, calendar: calendar) }
        let runs = runReading.activities
        recentRuns = runs
        recentRunHistoryComplete = runReading.didRead && !runReading.failed
        let runReadFailed = runReading.failed
        let recordings = await recordedStrength?.strengthActivities(from: start, to: now) ?? []
        let symptomDays = await weekReplanLoader?.cycleLogs?
            .symptomDays(for: profile, through: CalendarDay(now, calendar: calendar)) ?? []
        let (analysis, blockProgress) = await Task.detached(priority: .userInitiated) {
            let analysis = PlanAnalysis.run(
                profile: profile, sessions: sessions.filter { $0.startedAt >= start },
                exercises: exercises, settings: settings, now: now,
                runs: runs, routines: routines, runReadFailed: runReadFailed, recordings: recordings,
                calendar: calendar, symptomDays: symptomDays
            )
            let progress = PlanReviewer.blockProgress(
                blocks: profile.declaredBlocks, sessions: sessions, now: now, calendar: calendar
            )
            return (analysis, progress)
        }.value
        guard activeLoad == load else { return }
        let cardio = await readRecentCardio(from: start, to: now)
        guard activeLoad == load else { return }
        recentCardio = cardio
        calendarSessions = sessions
        weekSessions = sessions
        weekSessionsAvailable = true
        let today = CalendarDay(now, calendar: calendar)
        let completedSessions = sessions.filter { $0.isCompleted(through: now) }
        let declaredBlock = PlanSchedule.runningBlock(profile.declaredBlocks, today: today, calendar: calendar)
        blockStrengthCandidate = makePendingBlockStrengthCandidate(
            block: declaredBlock, routines: routines, sessions: sessions,
            rotationSessions: completedSessions, now: now
        )
        strengthRecordedDays = recordedStrengthDays(completedSessions, recordings: recordings, through: now)
        pendingRotationName = StrengthPlanningAssessment.InferredRotation.next(
            sessions: completedSessions, adjustments: profile.rotationAdjustments, now: now,
            calendar: calendar
        )?.next.name
        dayTraining = DayTraining.assess(
            sessions: sessions, recordings: recordings, runs: runs,
            planned: profile.goal?.scheduledRuns.filter { $0.day == today && !$0.isPostponed } ?? [],
            exercises: catalog, now: now, calendar: calendar
        )
        let progressRows = await interruptionProgressRows(blockProgress, now: now)
        guard activeLoad == load else { return }
        importedPlanProgress = progressRows
        skillGoalRows = makeSkillGoalRows(routines: routines, sessions: sessions)
        currentBlock = declaredBlock ?? analysis.currentBlock.flatMap { $0.isDeclared ? nil : $0 }
        updateMuscleBalance(
            block: settingsLoaded ? analysis.currentBlock : nil, routines: routines,
            exercises: exercises, settings: settings
        )
        suggestion = analysis.suggestion
        plan = analysis.plan
        findings = analysis.findings
        deloads = analysis.deloads
        recentDeloadQuestions = analysis.recentDeloadQuestions
        weeksSinceDeload = analysis.weeksSinceDeload
        lastRecoveryKind = analysis.lastRecoveryKind
        stalledLifts = analysis.liftsToUnblock
        let complete = settingsLoaded && loadedRoutines != nil && !runReadFailed
        analysisOutcome = cancelled || Task.isCancelled ? .cancelled : complete ? .succeeded : .partial
    }

    private func makeSkillGoalRows(routines: [Routine], sessions: [StrengthSession]) -> [SkillGoalRow] {
        routines.compactMap { routine in
            guard let goal = routine.skillGoal else { return nil }
            let result = SkillProgression.assess(goal, in: sessions.filter { $0.routineID == routine.id })
            return SkillGoalRow(id: routine.id, title: routine.name, goal: result.goalText, progress: result.summary)
        }
    }
}
