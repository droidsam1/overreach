import Analytics
import Domain
import Foundation
import Observation
import PresentationKit
import TrainingServices

/// A rule explanation with the strength of its evidence, as shown on the Plan screen.
public struct ExplainedLine: Hashable, Sendable {
    public let text: String
    public let evidence: String
    /// "Learn more" for this line (ADR-0030); often empty.
    public let readings: [Reading]

    init(text: String, evidence: EvidenceReference) {
        self.text = text
        self.evidence = evidence.level.displayName
        self.readings = FurtherReading.readings(for: evidence)
    }
}

/// What to do next: headline plus reasons.
public struct NextBlockState: Hashable, Sendable {
    /// "Strength block in 2 weeks, for 4–6 weeks."
    public let headline: String
    public let continuation: String?
    public let reasons: [ExplainedLine]
}

/// One block of the coming months.
public struct PlanRow: Identifiable, Hashable, Sendable {
    public let id: Int
    public let title: String
    public let isDeload: Bool
    public let start: Date
    public let weeks: Int
}

public struct DeloadRow: Identifiable, Hashable, Sendable {
    public struct Identifier: Hashable, Sendable {
        public let start: CalendarDay
        public let discipline: TrainingDiscipline?
    }

    public let id: Identifier
    public let start: Date
    public let end: Date
    public let reason: ExplainedLine
}

public struct DeloadQuestionRow: Identifiable, Hashable, Sendable {
    public let id: DeloadRow.Identifier
    public let details: DeloadQuestionDetails
}

/// An exercise in the priority-lift picker.
public struct PriorityLiftRow: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let name: String
    public let isSelected: Bool
}

/// A skill goal and its latest observable progression state for Plan and Progress.
public struct SkillGoalRow: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let title: String
    public let goal: String
    public let progress: String
}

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
    public private(set) var importedPlanProgress: [ImportedPlanProgressRow] = []
    public private(set) var skillGoalRows: [SkillGoalRow] = []
    public private(set) var isReviewingDeload = false
    public private(set) var weekReplanDetails: WeekReplanDetails?
    public private(set) var postMarathonReturnReview: PostMarathonReturnReview?
    private var activeLoad = UUID()
    public var canUndoWeekReplan: Bool { profile.weekReplanUndo?.applies(to: profile.goal) == true }
    public var canUndoPostMarathonReturn: Bool {
        profile.postMarathonReturnUndo?.applies(to: profile.goal) == true
    }
    private var deloads: [DetectedDeload] = []
    private var recentDeloadQuestions: [DetectedDeload] = []
    private var weeksSinceDeload: Int?
    private var lastRecoveryKind: LastRecovery.Kind?
    private var stalledLifts: [StalledLift] = []
    /// Recorded runs read for the analysis, for the single-session ceiling of dated runs.
    private(set) var recentRuns: [RunActivity] = []
    private(set) var recentRunningTracks: [String: RunningTrack] = [:]
    private(set) var recentRunHistoryComplete = false
    private(set) var recentCardio: [CardioActivity] = []
    /// Lifts whose next step was applied on this screen; their stall stays until new sessions show progress.
    private var changedLifts: Set<UUID> = []
    public private(set) var isApplyingLiftChange = false
    /// Completed and in-progress strength sessions of the last eight days, for this week's progress.
    private(set) var weekSessions: [StrengthSession] = []
    var weekSessionsAvailable = false
    var blockStrengthCandidate: PendingBlockStrength?
    var pendingRotationName: String?
    private(set) var strengthRecordedDays: Set<CalendarDay> = []
    public private(set) var muscleBalanceRows: [MuscleBalanceRow] = []
    private var balanceDismissalScope: String?
    private let dismissals: MuscleBalanceDismissals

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

    let profiles: any ProfileRepository
    var dayTraining = DayTraining()
    private let workouts: any WorkoutRepository
    private let exercises: any ExerciseRepository
    private let progression: any ProgressionSettingsRepository
    let routines: (any RoutineRepository)?
    let clock: @Sendable () -> Date
    let calendar: Calendar
    let runSources: [any MetricsSource]
    let activityMatchChoices: @MainActor () -> ActivityMatchChoices
    private let runningTrack: @Sendable (RunActivity) async -> RunningTrack?
    private let recordedStrength: (any RecordedStrengthSource)?
    private let weekReplanLoader: TrainingRecordLoader?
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
        weekReplanLoader: TrainingRecordLoader? = nil,
        runTemperature: @escaping @Sendable (RunActivity) async -> Double? = { _ in nil },
        runEnvironmentalAssessment: @escaping @Sendable (RunActivity) async -> RunEnvironmentalAssessment? =
            { _ in nil },
        runningTrack: @escaping @Sendable (RunActivity) async -> RunningTrack? = { _ in nil }
    ) {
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
            profiles: profiles, now: now, calendar: calendar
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

    public var next: NextBlockState? {
        guard let suggestion else { return nil }
        let when = suggestion.switchInWeeks == 0
            ? L10n.text("now")
            : L10n.format("in {1} weeks", suggestion.switchInWeeks)
        return NextBlockState(
            headline: L10n.format(
                "Optional {1} block {2}, for {3}–{4} weeks.", suggestion.next.displayName, when,
                suggestion.nextLengthWeeks.lowerBound, suggestion.nextLengthWeeks.upperBound
            ),
            continuation: suggestion.continuation.map {
                L10n.format("Continue {1} if it is working for you.", $0.displayName.lowercased())
            },
            reasons: suggestion.reasons.map { ExplainedLine(text: $0.text, evidence: $0.evidence) }
        )
    }

    public var findingLines: [ExplainedLine] {
        findings.map { ExplainedLine(text: $0.text(names: exerciseNames), evidence: $0.evidence) }
    }

    public var lastDeloadSummary: String? {
        weeksSinceDeload.map {
            if lastRecoveryKind == .detectedBreak, profile.countsBreaksAutomatically {
                switch $0 {
                case 0: return L10n.text("Last strength rest period less than a week ago")
                case 1: return L10n.text("Last strength rest period 1 week ago")
                default: return L10n.format("Last strength rest period {1} weeks ago", $0)
                }
            }
            return switch $0 {
            case 0: L10n.text("Last deload less than a week ago")
            case 1: L10n.text("Last deload 1 week ago")
            default: L10n.format("Last deload {1} weeks ago", $0)
            }
        }
    }

    public var hasRecoveryHistory: Bool { weeksSinceDeload != nil || !deloads.isEmpty }

    public var pendingDeloadRows: [DeloadQuestionRow] {
        recentDeloadQuestions.map(questionRow)
    }

    public var olderDeloadRows: [DeloadQuestionRow] {
        deloads.reversed().filter { $0.needsConfirmation && !recentDeloadQuestions.contains($0) }.map(questionRow)
    }

    private func questionRow(_ period: DetectedDeload) -> DeloadQuestionRow {
        DeloadQuestionRow(
            id: DeloadRow.Identifier(start: period.start, discipline: period.discipline),
            details: DeloadQuestionDetails(period: period, calendar: calendar)
        )
    }

    public var deloadRows: [DeloadRow] {
        deloads.reversed().filter { !$0.needsConfirmation }.map { period in
            let text: String
            switch (period.reason, period.discipline) {
            case (.noTraining, .strength): text = L10n.text("No strength workouts recorded")
            case (.noTraining, .running): text = L10n.text("No runs recorded")
            case (.noTraining, nil): text = L10n.text("No training recorded")
            case (.easyRuns, _): text = L10n.text("Only light running recorded")
            case (.reducedStrength, _): text = L10n.text("Strength training load was well below usual or planned")
            }
            return DeloadRow(
                id: DeloadRow.Identifier(start: period.start, discipline: period.discipline),
                start: period.start.startDate(in: calendar), end: period.end.startDate(in: calendar),
                reason: ExplainedLine(text: text, evidence: period.evidence)
            )
        }
    }

    public var planRows: [PlanRow] {
        plan.enumerated().map { index, block in
            PlanRow(
                id: index,
                title: block.focus?.displayName ?? (block.isTaper
                    ? L10n.text("Competition taper") : L10n.text("Optional low-stress week")),
                isDeload: block.isDeload,
                start: block.start.startDate(in: calendar),
                weeks: block.weeks
            )
        }
    }

    public func load() async {
        let load = UUID()
        activeLoad = load
        weekSessionsAvailable = false
        weekSessions = []
        recentRuns = []
        recentRunningTracks = [:]
        recentCardio = []
        recentRunHistoryComplete = false
        importedPlanProgress = []
        currentBlock = nil
        do {
            let loadedProfile = try await profiles.profile()
            guard activeLoad == load else { return }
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
            let planStart = firstPlanDay?.startDate(in: calendar) ?? start
            let sessions: [StrengthSession]
            do {
                sessions = try await workouts.sessions(from: min(planStart, start), to: now)
            } catch {
                let (reading, _) = await SourceReader(sources: runSources).readPlanRuns(
                    from: start, to: now, choices: activityMatchChoices().runs
                )
                guard activeLoad == load else { return }
                recentRuns = reading.activities
                recentRunHistoryComplete = reading.didRead && !reading.failed
                recentCardio = await readRecentCardio(from: start, to: now)
                guard activeLoad == load else { return }
                throw error
            }
            guard activeLoad == load else { return }
            errorMessage = nil
            if showsHybridCalendar { await loadCalendarRoutines() }
            guard activeLoad == load else { return }
            await analyse(sessions: sessions, from: start, now: now)
            await loadPostMarathonReturn(now: now, profile: profile, load: load)
        } catch {
            guard activeLoad == load else { return }
            isAnalysing = false
            blockStrengthCandidate = nil
            weekReplanDetails = nil
            postMarathonReturnReview = nil
            muscleBalanceRows = []
            errorMessage = L10n.text("Could not load your plan.")
        }
    }

    public func toggleSpecialization(_ muscle: MuscleGroup) async {
        guard let currentBlock, specializationOptions.contains(where: { $0.value == muscle }),
              let index = profile.declaredBlocks.lastIndex(of: currentBlock) else { return }
        var updated = profile
        var muscles = specializedMuscles
        if muscles.remove(muscle) == nil { muscles.insert(muscle) }
        updated.declaredBlocks[index].specializedMuscles = muscles.isEmpty ? nil : muscles
        await persist(updated)
    }

    public func dismissMuscleBalance(_ id: String) {
        guard let scope = balanceDismissalScope else { return }
        dismissals.dismiss(id, in: scope)
        muscleBalanceRows.removeAll { $0.id == id }
    }

    // MARK: Actions

    public func applyWeekReplan(_ details: WeekReplanDetails) async {
        guard weekReplanDetails?.review == details.review else { return }
        await saveWeekReplan { try await $0.apply(details.review) }
    }

    public func declineWeekReplan(_ details: WeekReplanDetails) async {
        guard weekReplanDetails?.review == details.review else { return }
        await saveWeekReplan { try await $0.decline(details.review) }
    }

    public func undoWeekReplan() async {
        guard canUndoWeekReplan else { return }
        await saveWeekReplan { try await $0.undo() }
    }

    public func applyPostMarathonReturn(
        alternative: PostMarathonReturn.Alternative = .easier
    ) async {
        guard let review = postMarathonReturnReview else { return }
        await savePostMarathonReturn { try await $0.apply(review, alternative: alternative) }
    }
    public func declinePostMarathonReturn() async {
        guard let review = postMarathonReturnReview else { return }
        await savePostMarathonReturn { try await $0.decline(review) }
    }
    public func undoPostMarathonReturn() async { await savePostMarathonReturn { try await $0.undo() } }

    private func savePostMarathonReturn(
        _ action: (PostMarathonReturnActions) async throws -> Void
    ) async {
        guard !isSavingProfile else { return }
        isSavingProfile = true
        defer { isSavingProfile = false }
        do {
            try await action(PostMarathonReturnActions(profiles: profiles))
            savedChangeCount += 1
            await load()
        } catch {
            await load()
            errorMessage = L10n.text("Your plan changed. Review the latest schedule.")
        }
    }

    private func loadPostMarathonReturn(now: Date, profile: AthleteProfile, load: UUID) async {
        guard profile.goal?.scheduledRuns.contains(where: { $0.isConfirmedRoadMarathon }) == true,
              let snapshot = await weekReplanLoader?.load(now: now, profile: profile, calendar: calendar),
              activeLoad == load else { return }
        var record = snapshot.record
        record.routines = availableRoutines
        record.exercises = catalog
        guard let review = record.postMarathonReturnReview(
            profile: profile, today: CalendarDay(now, calendar: calendar), now: now, calendar: calendar
        ) else {
            postMarathonReturnReview = nil
            return
        }
        postMarathonReturnReview = review
    }

    private func saveWeekReplan(_ action: (WeekReplanActions) async throws -> Void) async {
        guard !isSavingProfile else { return }
        isSavingProfile = true
        defer { isSavingProfile = false }
        do {
            try await action(WeekReplanActions(profiles: profiles))
            savedChangeCount += 1
            await load()
        } catch WeekReplanActions.Failure.planChanged, WeekReplanActions.Failure.proposalDeclined {
            await load()
            errorMessage = L10n.text("Your plan changed. Review the latest schedule.")
        } catch {
            errorMessage = L10n.text("Could not save your plan. Try again.")
        }
    }

    public func reviewDeload(id: DeloadRow.Identifier, accepted: Bool) async {
        guard !isReviewingDeload, let period = deloads.first(where: {
            $0.start == id.start && $0.discipline == id.discipline && $0.needsConfirmation
        }) else { return }
        isReviewingDeload = true
        defer { isReviewingDeload = false }
        do {
            var updated = try await profiles.profile()
            updated.recordDeloadDecision(DeloadDecision(
                start: period.start, end: period.end, reason: period.reason, accepted: accepted,
                discipline: period.discipline
            ))
            try await profiles.save(updated)
            savedChangeCount += 1
            await load()
        } catch {
            errorMessage = L10n.text("Could not save your plan. Try again.")
        }
    }

    public func resetRunningPlanEditor() {
        runningDraft = RunningPlanDraft(goal: profile.goal)
    }

    @discardableResult
    public func saveRunningPlan() async -> Bool {
        guard canSaveRunningPlan, var goal = profile.goal else { return false }
        goal.running = runningDraft.goal
        await save(goal: goal)
        return profile.goal == goal
    }

    public func setGoal(kind: TrainingGoal.Kind) async {
        guard kind != goalKind else { return }
        var goal = profile.goal ?? TrainingGoal(kind: kind)
        goal.kind = kind
        await save(goal: goal)
    }

    public func setPriority(_ priority: DisciplinePriority) async {
        guard !isSavingProfile, priority != disciplinePriority else { return }
        var goal = profile.goal ?? TrainingGoal(kind: goalKind)
        goal.priority = priority == .balanced ? nil : priority
        await save(goal: goal)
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
        var goal = profile.goal ?? TrainingGoal(kind: goalKind)
        goal.targetDate = date.map { CalendarDay($0, calendar: calendar) }
        await save(goal: goal)
    }

    public func togglePriorityLift(_ exerciseID: UUID) async {
        var goal = profile.goal ?? TrainingGoal(kind: goalKind)
        if let index = goal.priorityLifts.firstIndex(of: exerciseID) {
            goal.priorityLifts.remove(at: index)
        } else {
            goal.priorityLifts.append(exerciseID)
        }
        await save(goal: goal)
    }

    /// Declares the block chosen in `newBlockFocus` / `newBlockWeeks`, starting today.
    public func startNewBlock() async {
        let weeks = min(max(newBlockWeeks, newBlockWeeksRange.lowerBound), newBlockWeeksRange.upperBound)
        await startBlock(focus: newBlockFocus, weeks: weeks)
    }

    /// Declares a block starting today.
    public func startBlock(focus: TrainingFocus, weeks: Int) async {
        var updated = profile
        updated.declaredBlocks.append(
            TrainingBlock(focus: focus, start: CalendarDay(clock(), calendar: calendar), plannedWeeks: weeks, isDeclared: true)
        )
        await persist(updated)
    }

    // MARK: Private

    private func save(goal: TrainingGoal) async {
        var updated = profile
        updated.goal = goal
        await persist(updated)
    }

    private func persist(_ updated: AthleteProfile) async {
        guard !isSavingProfile else { return }
        isSavingProfile = true
        defer { isSavingProfile = false }
        do {
            try await profiles.save(updated)
            savedChangeCount += 1
            profile = updated
            await load()
        } catch {
            errorMessage = L10n.text("Could not save your plan. Try again.")
        }
    }

    /// Runs `PlanAnalysis` off the main actor: with years of history it is the heaviest work in the app.
    private func analyse(sessions: [StrengthSession], from start: Date, now: Date) async {
        let load = activeLoad
        isAnalysing = true
        defer {
            if activeLoad == load { isAnalysing = false }
        }
        let settings: [UUID: ProgressionSettings]
        let settingsLoaded: Bool
        do {
            settings = try await progression.allProgressionSettings()
            settingsLoaded = true
        } catch {
            settingsLoaded = false
            settings = [:]
            errorMessage = L10n.text("Some exercise settings could not be read, so this analysis may be incomplete.")
        }
        let exercises = Dictionary(catalog.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let calendar = calendar
        let routines = (try? await routines?.allRoutines()) ?? []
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
            profile: profile, now: now, sessions: sessions, runReading: runReading, calendar: calendar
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
        let recordings = (try? await recordedStrength?.strengthActivities(from: start, to: now)) ?? []
        let (analysis, blockProgress) = await Task.detached(priority: .userInitiated) {
            let analysis = PlanAnalysis.run(
                profile: profile, sessions: sessions.filter { $0.startedAt >= start },
                exercises: exercises, settings: settings, now: now,
                runs: runs, routines: routines, runReadFailed: runReadFailed, recordings: recordings, calendar: calendar
            )
            let progress = PlanReviewer.blockProgress(
                blocks: profile.declaredBlocks, sessions: sessions, now: now, calendar: calendar
            )
            return (analysis, progress)
        }.value
        guard activeLoad == load else { return }
        let weekStart = CalendarDay(now, calendar: calendar).adding(days: -7, calendar: calendar)
        let cardio = await readRecentCardio(from: start, to: now)
        guard activeLoad == load else { return }
        recentCardio = cardio
        weekSessions = sessions.filter { $0.startedAt >= weekStart.startDate(in: calendar) }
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
        importedPlanProgress = ImportedPlanProgressRow.availableRows(blockProgress, in: calendar)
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
    }

    private func makeSkillGoalRows(routines: [Routine], sessions: [StrengthSession]) -> [SkillGoalRow] {
        routines.compactMap { routine in
            guard let goal = routine.skillGoal else { return nil }
            let result = SkillProgression.assess(goal, in: sessions.filter { $0.routineID == routine.id })
            return SkillGoalRow(id: routine.id, title: routine.name, goal: result.goalText, progress: result.summary)
        }
    }
}

extension PlanModel {
    /// Current stalled lifts, the longest-stalled first, each with one next step.
    public var liftsToUnblockRows: [LiftToUnblockRow] {
        stalledLifts.map { lift in
            LiftToUnblockRow(
                lift: lift, name: exerciseNames[lift.exerciseID] ?? L10n.text("An exercise"),
                applied: changedLifts.contains(lift.exerciseID), calendar: calendar,
                format: Format(weightUnit: profile.weightUnit)
            )
        }
    }

    private func updateMuscleBalance(
        block: TrainingBlock?, routines: [Routine], exercises: [UUID: Exercise], settings: [UUID: ProgressionSettings]
    ) {
        muscleBalanceRows = []
        balanceDismissalScope = nil
        guard let block, block.isDeclared else { return }
        let scope = "plan.\(block.start)"
        balanceDismissalScope = scope
        let findings = MuscleBalance.findings(
            plan: block, routines: routines, exercises: exercises, exerciseSettings: settings, profile: profile,
            evaluationDay: CalendarDay(clock(), calendar: calendar)
        )
        muscleBalanceRows = dismissals.visible(MuscleBalanceAudit.rows(for: findings), in: scope)
    }

    /// Saves the setting change behind the lift's next step (after the user confirmed `LiftChange`).
    public func applyNextStep(for exerciseID: UUID) async {
        guard !isApplyingLiftChange, !changedLifts.contains(exerciseID),
              let lift = stalledLifts.first(where: { $0.exerciseID == exerciseID }),
              let step = lift.nextStep, let settings = lift.applying(step) else { return }
        isApplyingLiftChange = true
        defer { isApplyingLiftChange = false }
        do {
            try await progression.save(settings, for: exerciseID)
            savedChangeCount += 1
            changedLifts.insert(exerciseID)
            errorMessage = nil
        } catch {
            errorMessage = L10n.text("Could not save the exercise settings. Try again.")
        }
    }
}
