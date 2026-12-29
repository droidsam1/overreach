import Analytics
import Domain
import Foundation
import Observation
import PresentationKit
import TrainingServices

/// State and actions of the Today screen (ADR-0003, ADR-0014): dependencies come in as `Domain` protocols, the
/// view only reads state and calls actions.
@MainActor
@Observable
public final class TodayModel {
    public private(set) var metrics: DailyMetrics?
    /// The last 7 days (today included), merged across sources, oldest first. Days without data are left out.
    public private(set) var week: [DailyMetrics] = []
    /// The week plus the week before it, so readings before an early race in the week can be compared.
    var recentNights: [DailyMetrics] = []
    public private(set) var readiness = Readiness(level: .unknown, reasons: [.missingData])
    public private(set) var isLoading = false
    /// Sources that failed during the last load. The screen still shows whatever the others returned.
    public private(set) var failedSources: [DataSourceKind] = []
    /// Why each failed source failed (the system's own message), so the screen can say more than "failed".
    var failureReasons: [DataSourceKind: String] = [:]
    var dismissedSourceWarningSignature: String?
    let saveDismissedSourceWarningSignature: @MainActor (String?) -> Void
    /// Set when asking a source for access failed, e.g. Apple Health without the HealthKit entitlement.
    public private(set) var accessError: String?
    /// Today's check-in, once filled in.
    public private(set) var checkIn: CheckIn?
    /// Optional fuelling context or a clinician referral; never a nutrition target (ADR-0059).
    public private(set) var fuellingGuidance: FuellingGuidance?
    /// What to do with today's localized pain or soreness area, when the check-in reports one (ADR-0051).
    public private(set) var painGuidance: PainGuidanceCard?
    private var sleepDurationChange: SleepDurationChange.Finding?
    /// Supporting sleep context only: this observation never changes the readiness light or hero.
    public var sleepDurationExplanation: String? {
        guard showsTrainingGuidance, symptomAdvice == nil, visiblePainGuidance == nil,
              !week.contains(where: { ($0.sleepSeconds ?? .infinity) < 6 * 3_600 }),
              let change = sleepDurationChange else { return nil }
        return L10n.format(
            "Recorded sleep was {1} h in the recent 7 nights versus {2} h in the preceding 28 nights. "
                + "Coverage: {3}/7 and {4}/28 completed Garmin nights. "
                + "This heuristic is a reason to review your schedule, not your sleep requirement. "
                + "Review sleep in Recovery if scheduling limits your opportunity.",
            format.number(change.recentWindow.medianSeconds / 3_600, maxFractionDigits: 1),
            format.number(change.baselineWindow.medianSeconds / 3_600, maxFractionDigits: 1),
            String(change.recentWindow.nightsWithData), String(change.baselineWindow.nightsWithData)
        )
    }
    /// Keep a separate reassurance about soreness out of an active symptom precaution.
    public var visiblePainGuidance: PainGuidanceCard? {
        guard showsTrainingGuidance || painGuidance?.needsEmergencyCare == true else { return nil }
        guard let painGuidance else { return nil }
        return painGuidance.emphasis != .calm || symptomAdvice == nil ? painGuidance : nil
    }
    var weekProgress: WeekProgress?
    var completedWeekSessions: [TodayCompletedSession] = []
    var recordedDaysThisWeek: [RecordedDay] = []
    public private(set) var recordedCardioThisWeek: [CardioActivitySummary] = []
    var plannedWeekOccurrences: [TodayPlannedOccurrence] = []
    var strengthTargetMet = false
    var calendarWeekStrengthTargetMet: Bool?
    /// How long today's planned routine usually takes, from its last completed session.
    var usualStrengthMinutes: Int?
    /// Set by `answerQuickCheckIn(_:)` when the answer calls for the full check-in; the next answer resets it.
    public internal(set) var quickCheckInNeedsDetails = false
    var recentRunPain = false
    public private(set) var recentTrainingDays: [RecentTrainingDay] = []
    public private(set) var scheduledStrengthToday: ScheduledTrainingRow?
    var pendingBlockStrength: PendingBlockStrength?
    private var rotationSummary: String?
    public var pendingRotationSummary: String? { showsTrainingGuidance ? rotationSummary : nil }
    public internal(set) var scheduledRunsToday: [ScheduledTrainingRow] = []
    public internal(set) var strengthOption: StrengthOption?
    var optionalExtraCandidates: [OptionalRoutineExtra] = []
    public internal(set) var runningOption: RunningOption?
    public private(set) var runLinkSuggestions: [RunLinkSuggestion] = []
    /// A recorded run to ask about pain, for goals that aim for pain-free running.
    public internal(set) var runPainPrompt: RunPainPrompt?
    public internal(set) var runEffortPrompt: RunEffortPrompt?
    /// Neutral comparison of confirmed repeat easy-run effort, shown only without symptom precautions.
    public private(set) var easyRunEffortContext: String?
    public internal(set) var deloadFollowUp: DeloadFollowUpCard?
    var keptPlannedRunDay: CalendarDay?
    /// Rest days of the projected strength rotation scored as run windows, from today to the end of the cycle.
    var runWindows: [RunWindow] = []
    var runProgression: RunWalkProgression.Result?
    var dismissedRunOfferDay: CalendarDay?
    private var hasRunningGoal = false
    public let rotationFeedback: RotationFeedback
    var rotationDecision: TodayRotationDecision?
    var legResponseRelevant = false
    var liftRunContext: LiftRunContext?
    var rotationSwapRoutine: Routine?
    var nameBasedRotationRoutine: UUID?
    var dismissedRotationDay: CalendarDay?
    let saveDismissedRotationDay: @MainActor (CalendarDay) -> Void
    public internal(set) var isAcceptingRotation = false
    public internal(set) var choiceSaveError: String?
    @ObservationIgnored var retryChoice: (@MainActor () async -> Void)?
    public internal(set) var rotationSaveError: String?
    var heroTrainingAction: NextAction = .train
    /// A deload proposal (training reinforced by recovery, `deload-recovery-signals`) or the deload week in progress.
    public internal(set) var deloadAdvice: DeloadAdvice?
    /// The next session with the deload applied, when the app knows which session comes next.
    public internal(set) var deloadSession: DeloadSessionPreview?
    /// Workouts the athlete can say they will do next, when there is no plan (most recent first, or rotation order).
    public internal(set) var strengthChoices: [StrengthChoice] = []
    /// What the app knows about the next session: the detected rotation, or that it cannot tell.
    public internal(set) var strengthChoiceNote: String?
    var recentWorkouts: WorkoutContext?
    var strengthInputs: StrengthInputs?
    var optionalStrengthDay: CalendarDay?
    var chosenWorkout: (day: CalendarDay, id: String)?
    var trainingReadFailed = false
    private var activeLoad: UUID?
    var loadedDay: CalendarDay?
    /// Today was marked as a deliberate rest (ADR-0041, rule 7).
    public internal(set) var restLoggedToday = false
    /// Tomorrow's planned session, for the calm confirmation after logging rest.
    var tomorrowSessions: [TodayDone.NextSession] = []
    var completedSessions: [TodayDone.Session] = []
    /// Whether a Garmin account is connected (ADR-0022).
    public private(set) var isGarminConnected = false
    /// What the record holds, for the sections that need data (ADR-0041, rule 6).
    var recoveryReadingCount = 0
    var loggedSessionCount = 0
    var loggedRunCount = 0
    /// The person said they use a Garmin (first-run setup).
    var wearsGarmin = false
    public var showsTrainingGuidance: Bool { fuellingGuidance?.needsClinician != true }

    var movementAdvice: [MovementNote] = []

    let companionAnswers: DogWalkAnswers

    let dogRunAnswers: DogRunAnswers
    var dogRunCandidates: [RunDeduplication.CombinedRun] = []

    let profileQuestions: ProfileQuestionLog
    var questionProfile: AthleteProfile?

    public var maintenanceContext: String? {
        guard let day = loadedDay, let intent = questionProfile?.strengthMaintenance,
              intent.contains(day) else { return nil }
        let priority: String = switch intent.priority {
        case .running: L10n.text("Running priority")
        case .busySchedule: L10n.text("Busy schedule")
        case .strengthRetention: L10n.text("Strength retention")
        }
        let dates = L10n.format("Strength maintenance · {1} · {2}–{3}", priority,
                                intent.start.startDate(in: calendar).formatted(date: .abbreviated, time: .omitted),
                                intent.end.startDate(in: calendar).formatted(date: .abbreviated, time: .omitted))
        let review = day >= intent.review ? L10n.text("Review your maintenance dose in Plan.") : ""
        return [dates, L10n.text("The reduced set dose does not override today's readiness or symptom limits."), review]
            .filter { !$0.isEmpty }.joined(separator: " ")
    }
    let saveDismissedRunOfferDay: @MainActor (CalendarDay) -> Void
    var movementWalks: [WalkBout] = []
    var movementRoutine = WalkingRoutine()
    var movementNow: Date?
    var usualSteps: Double?

    private let recordLoader: TrainingRecordLoader
    private let activityMatchChoices: @MainActor () -> ActivityMatchChoices
    private let sources: [any MetricsSource]
    let garmin: (any GarminAccount)?
    let profiles: (any ProfileRepository)?
    private let bodyMass: (any BodyMassSource)?
    /// Menstrual events and tracking mode of the last load, for phase-aware baselines (`cycle-phase-baselines`).
    private var cycleContext: CycleContext?
    let checkIns: (any CheckInRepository)?
    let backup: (any BackupService)?
    private let workouts: (any WorkoutRepository)?
    let readinessSettings: ReadinessRules.Settings
    let calendar: Calendar
    var format: Format

    // MARK: Screen state

    public private(set) var weekReplanReason: String?
    public private(set) var postMarathonReturnAssessment: PostMarathonReturn.Assessment?

    public internal(set) var newSectionHints: [String] = []
    let sectionHints: SectionHints

    var activeLoadCount = 0
    var promptHandledLoad = -1

    /// What the light means for today's training.
    public var readinessAdvice: String {
        if let symptomAdvice { return symptomAdvice }
        return switch readiness.level {
        case .green where scheduledStrengthToday != nil || !scheduledRunsToday.isEmpty: L10n.text("Train as planned.")
        case .green: L10n.text("Ready to train.")
        case .amber: hasRunningGoal || scheduledStrengthToday != nil ? L10n.text("Keep it easy today.")
            : L10n.text("Keep it easy today. Run at a pace you can talk at, or lift with light effort.")
        case .red: L10n.text("Make it a recovery day: a walk or a very easy session. If you lift, keep it light (RPE 6 or less).")
        case .unknown: L10n.text("Not enough data yet to judge today.")
        }
    }

    // Every number says what kind it is (evidence review 2026-11, §5): measured by the devices, estimated by them, or
    // computed by Overreach. Sleep stages, Garmin's scores and VO2max are the watch's estimates and never feed a rule.

    /// - Parameter sources: metric sources in priority order. When two sources report the same value,
    ///   the first one wins (e.g. `[garmin, appleHealth]`).
    /// - Parameter checkIns: today's check-in adds how the user feels (and "sick") to the readiness light.
    /// - Parameter cycle: menstrual flow from Apple Health, read only for a natural cycle (ADR-0009).
    /// - Parameter activity: walks from Apple Health or Garmin (ADR-0010). Steps come from `sources`.
    /// - Parameter dismissedRunOfferDay: the last day the athlete said "Not today" to the run offer, kept on the
    ///   device (not in backups, reports or the profile); `saveDismissedRunOfferDay` stores a new one.
    public init(
        sources: [any MetricsSource], activity: [any ActivitySource] = [], checkIns: (any CheckInRepository)? = nil,
        backup: (any BackupService)? = nil,
        garmin: (any GarminAccount)? = nil, profiles: (any ProfileRepository)? = nil,
        workouts: (any WorkoutRepository)? = nil, exercises: (any ExerciseRepository)? = nil,
        recordedStrength: (any RecordedStrengthSource)? = nil, routines: (any RoutineRepository)? = nil,
        progression: (any ProgressionSettingsRepository)? = nil, cycle: (any CycleSource)? = nil,
        bodyMass: (any BodyMassSource)? = nil,
        activityMatchChoices: @escaping @MainActor () -> ActivityMatchChoices = { .init() },
        dogWalkAnswers: [WalkCompanionAnswer] = [],
        saveDogWalkAnswers: @escaping @MainActor ([WalkCompanionAnswer]) -> Void = { _ in },
        companionAnswers: DogWalkAnswers? = nil,
        dogRunAnswers: DogRunAnswers = DogRunAnswers(),
        profileQuestions: ProfileQuestionLog = ProfileQuestionLog(), sectionHints: SectionHints = SectionHints(),
        dismissedRunOfferDay: CalendarDay? = nil,
        saveDismissedRunOfferDay: @escaping @MainActor (CalendarDay) -> Void = { _ in },
        dismissedRotationDay: CalendarDay? = nil,
        saveDismissedRotationDay: @escaping @MainActor (CalendarDay) -> Void = { _ in },
        dismissedSourceWarningSignature: String? = nil,
        saveDismissedSourceWarningSignature: @escaping @MainActor (String?) -> Void = { _ in },
        rotationFeedback: RotationFeedback = RotationFeedback(),
        readinessSettings: ReadinessRules.Settings = ReadinessRules.Settings(), calendar: Calendar = .current,
        format: Format = Format()
    ) {
        self.bodyMass = bodyMass
        self.rotationFeedback = rotationFeedback
        self.activityMatchChoices = activityMatchChoices
        self.profileQuestions = profileQuestions
        self.sectionHints = sectionHints
        self.companionAnswers = companionAnswers ?? DogWalkAnswers(dogWalkAnswers, save: saveDogWalkAnswers)
        self.dogRunAnswers = dogRunAnswers
        self.dismissedRunOfferDay = dismissedRunOfferDay
        self.saveDismissedRunOfferDay = saveDismissedRunOfferDay
        self.dismissedRotationDay = dismissedRotationDay
        self.saveDismissedRotationDay = saveDismissedRotationDay
        self.dismissedSourceWarningSignature = dismissedSourceWarningSignature
        self.saveDismissedSourceWarningSignature = saveDismissedSourceWarningSignature
        recordLoader = TrainingRecordLoader(
            sources: sources, activity: activity, checkIns: checkIns, workouts: workouts, exercises: exercises,
            recordedStrength: recordedStrength, routines: routines, progression: progression, cycle: cycle
        )
        self.sources = sources
        self.garmin = garmin
        self.profiles = profiles
        self.checkIns = checkIns
        self.backup = backup
        self.workouts = workouts
        self.readinessSettings = readinessSettings
        self.calendar = calendar
        self.format = format
    }

    public func load(now: Date = .now) async {
        let loadID = UUID()
        activeLoad = loadID
        activeLoadCount += 1
        isLoading = true
        defer {
            if activeLoad == loadID {
                isLoading = false
                activeLoad = nil
            }
        }

        let calendar = calendar
        let today = CalendarDay(now, calendar: calendar)
        if loadedDay != today {
            loadedDay = nil
            resetForLoad()
        }
        if optionalStrengthDay != today { optionalStrengthDay = nil }
        let storedProfile = try? await profiles?.profile()
        async let garminConnection = garmin?.connection()
        let matchChoices = activityMatchChoices()
        let snapshot = await recordLoader.load(
            now: now, profile: storedProfile, settings: readinessSettings,
            activityMatchChoices: matchChoices, calendar: calendar
        )
        guard activeLoad == loadID else { return }
        var profile = storedProfile
        var linkSuggestions: [RunLinkSuggestion] = []
        if let storedProfile, let profiles {
            let runs = RunDeduplication.resolve(snapshot.runOriginals, choices: matchChoices.runs)
                .activities(for: .planCompletion)
            profile = await RunCompletionSync.reconcile(
                storedProfile, runs: runs, sessions: snapshot.sessionsFailed ? [] : snapshot.record.sessions,
                repository: profiles, now: now, calendar: calendar
            )
            if let goal = profile?.goal, goal.kind == .hybrid {
                let candidates = runs.map { $0.applying(profile?.timeTrialRuns ?? []) }
                linkSuggestions = NearbyRunMatching.find(
                    schedule: goal.scheduledRuns, runs: candidates, now: now, calendar: calendar
                ).suggested.map { RunLinkSuggestion($0, calendar: calendar) }
            }
        }
        let fuelling = await snapshot.fuellingAssessment(
            profile: profile, source: bodyMass, now: now, calendar: calendar
        )
        let settings = readinessSettings
        let (assessment, weekReplan) = await Task.detached(priority: .userInitiated) {
            let assessment = snapshot.assessment(profile: profile, now: now, settings: settings, calendar: calendar)
            let weekReplan = snapshot.weekReplan(
                profile: profile, now: now, readinessSettings: settings, calendar: calendar
            )
            return (assessment, weekReplan)
        }.value
        let garminConnected = await garminConnection != nil
        guard activeLoad == loadID else { return }
        resetForLoad()
        runLinkSuggestions = linkSuggestions
        if let profile { format.weightUnit = profile.weightUnit }
        fuellingGuidance = FuellingGuidance(
            cue: fuelling.cue, menstrualFlags: fuelling.menstrualFlags, reportedConcern: fuelling.reportedConcern
        )
        cycleContext = snapshot.record.cycle
        let goal = profile?.goal.flatMap { $0.kind == .hybrid ? $0 : nil }
        hasRunningGoal = goal?.running.map { $0.distanceMeters > 0 } ?? false
        loadedDay = today
        restLoggedToday = profile?.restDays.contains(today) ?? false
        let weekStart = today.adding(days: -6, calendar: calendar)
        let history = snapshot.record.metrics
        recoveryReadingCount = history.filter {
            $0.sleepSeconds != nil || $0.restingHeartRate != nil || $0.hrvNightlyAverageMs != nil
        }.count
        updateRecordedHistory(snapshot, goal: goal, now: now)
        week = history.filter { $0.day >= weekStart }
        recentNights = history.filter { $0.day >= weekStart.adding(days: -7, calendar: calendar) }
        metrics = history.last { $0.day == today }
        failedSources = snapshot.metrics.failedSources
        failureReasons = Dictionary(
            snapshot.metrics.failures.map { ($0.source, $0.reason) }, uniquingKeysWith: { first, _ in first }
        )
        checkIn = snapshot.checkIn
        painGuidance = snapshot.localizedPainGuidance(calendar: calendar).map(PainGuidanceCard.init)
        easyRunEffortContext = symptomAdvice == nil ? assessment.easyRunEffort.map(easyRunEffortText) : nil
        isGarminConnected = garminConnected
        wearsGarmin = profile?.wearables.contains(.garmin) ?? false
        questionProfile = profile
        readiness = assessment.availableReadiness
        weekReplanReason = weekReplan.map { WeekReplanText.leadingReason($0.proposal) }
        postMarathonReturnAssessment = snapshot.postMarathonReturn(profile: profile, now: now, calendar: calendar)
        deloadAdvice = workouts == nil ? nil : assessment.deload.map {
            DeloadAdvice.make(
                $0, exercises: snapshot.record.exercises, calendar: calendar, format: format,
                weeklyLoad: assessment.weeklyLoad?.change
            )
        }
        optionalExtraCandidates = snapshot.sessionsFailed ? [] : OptionalRoutineExtra.make(
            blocks: profile?.declaredBlocks ?? [], routines: snapshot.record.routines,
            sessions: snapshot.record.sessions, now: now, calendar: calendar
        )
        loadRecentTraining(
            in: weekStart...today, now: now, profile: profile, snapshot: snapshot, runningBreak: assessment.runningBreak
        )
    }

    private func updateRecordedHistory(_ snapshot: TrainingRecordLoader.Snapshot, goal: TrainingGoal?, now: Date) {
        loggedSessionCount = snapshot.record.sessions.count + snapshot.strengthOriginals.count
            + snapshot.record.cardio.count
        recordedCardioThisWeek = TodayWeek.recordedCardio(
            snapshot.record.cardio, now: now, calendar: calendar, format: format
        )
        if let interval = calendar.dateInterval(of: .weekOfYear, for: now) {
            recordedDaysThisWeek = TodayWeekCompletedSessions.recordedDays(
                record: snapshot.record, goal: goal,
                from: CalendarDay(interval.start, calendar: calendar), through: now, calendar: calendar
            )
        } else {
            recordedDaysThisWeek = []
        }
        loggedRunCount = snapshot.runOriginals.count
    }

    func date(_ day: CalendarDay) -> String {
        let formatter = DateFormatter()
        formatter.locale = format.locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter.string(from: day.startDate(in: calendar))
    }

    private func resetForLoad() {
        newSectionHints = []
        scheduledStrengthToday = nil
        pendingBlockStrength = nil
        completedSessions = []
        rotationSummary = nil
        scheduledRunsToday = []
        weekProgress = nil
        weekReplanReason = nil
        strengthTargetMet = false
        calendarWeekStrengthTargetMet = nil
        usualStrengthMinutes = nil
        strengthOption = nil
        optionalExtraCandidates = []
        strengthInputs = nil
        runningOption = nil
        runWindows = []
        runProgression = nil
        heroTrainingAction = .train
        rotationDecision = nil
        liftRunContext = nil
        legResponseRelevant = false
        rotationSwapRoutine = nil
        nameBasedRotationRoutine = nil
        rotationSaveError = nil
        recentRunPain = false
        resetRecentPrompts()
        runLinkSuggestions = []
        dogRunCandidates = []
    }

    private func loadRecentTraining(
        in range: ClosedRange<CalendarDay>, now: Date, profile: AthleteProfile?,
        snapshot: TrainingRecordLoader.Snapshot, runningBreak: DetectedDeload?
    ) {
        sleepDurationChange = snapshot.sleepDurationChange(now: now, calendar: calendar)
        let record = snapshot.record
        trainingReadFailed = record.runReadFailed || snapshot.sessionsFailed
        let choices = activityMatchChoices()
        let since = range.upperBound.adding(days: 1 - RunCompanionSlots.lookbackDays, calendar: calendar)
            .startDate(in: calendar)
        let companionRuns = snapshot.runOriginals.filter {
            $0.startedAt >= since && $0.durationSeconds.isFinite && $0.durationSeconds > 0
                && $0.startedAt.addingTimeInterval($0.durationSeconds) <= now
        }
        dogRunCandidates = RunDeduplication.resolve(companionRuns, choices: choices.runs).runs
        recentTrainingDays = RecentTraining(calendar: calendar, format: format).days(
            in: range, through: now, metrics: week, checkIns: record.checkIns,
            runs: snapshot.runOriginals, sessions: record.sessions, recordings: snapshot.strengthOriginals,
            exercises: record.exercises, choices: choices,
            races: (profile?.goal?.scheduledRuns ?? []).compactMap { $0.purpose == .race ? $0.completion : nil }
        )
        let today = range.upperBound
        let goal = profile?.goal.flatMap { $0.kind == .hybrid ? $0 : nil }
        let training = snapshot.dayTraining(profile: profile, now: now, calendar: calendar)
        let adjustments = profile?.rotationAdjustments ?? []
        let rotation = snapshot.sessionsFailed ? nil : RotationProjection.project(
            sessions: record.sessions, exercises: record.exercises, now: now, calendar: calendar,
            adjustments: adjustments
        )
        loadRunningPlan(
            goal: goal, effortReports: profile?.runEffortReports ?? [], today: today, now: now, runs: record.runs,
            runningBreak: runningBreak, runReadFailed: record.runReadFailed,
            lowerBody: training.lowerBody,
            rotation: rotation, blocks: profile?.declaredBlocks ?? []
        )
        let assignment = goal?.scheduledStrength.first { $0.day == today }
        let currentBlock = PlanSchedule.runningBlock(profile?.declaredBlocks ?? [], today: today, calendar: calendar)
        let strengthAnswers = strengthPlanningAnswers(
            goal: goal, profile: profile, currentBlock: currentBlock, snapshot: snapshot, now: now
        )
        loadWeekProgress(strengthAnswers.calendar)
        let blockStrengthUnavailable = loadBlockStrength(
            strengthAnswers.block, schedule: goal?.scheduledStrength ?? [], today: today
        )
        let assignedRoutine = assignment?.routineID.flatMap { id in record.routines.first { $0.id == id } }
        loadWorkoutContext(today: today, profile: profile, record: record,
                           plannedRoutine: assignedRoutine ?? pendingBlockStrength?.routine, now: now,
                           sessionsAvailable: !snapshot.sessionsFailed)
        updateDeloadSession()

        scheduledStrengthToday = assignment.map {
            ScheduledTrainingRow.strength($0, routine: assignedRoutine, sessions: record.sessions,
                                          now: now, calendar: calendar)
        }
        usualStrengthMinutes = assignment?.routineID.flatMap { id in
            record.sessions.filter { $0.routineID == id && $0.isCompleted(through: now) }
                .max { $0.startedAt < $1.startedAt }?.durationSeconds
        }.map { max(5, Int((($0 / 60) / 5).rounded()) * 5) }
        let activeRuns = goal?.scheduledRuns.filter { $0.day == today && !$0.isPostponed } ?? []
        tomorrowSessions = TodayDone.outlook(
            goal: goal, today: today, routines: record.routines, format: format, calendar: calendar
        )
        let strengthDone = training.hasStrength
        let (resolved, usesRotation) = currentRotationStrength(.init(
            rotation: rotation, today: today, record: record, adjustments: adjustments,
            assignment: assignment, blockStrengthUnavailable: blockStrengthUnavailable,
            strengthDone: strengthDone
        ))
        rotationSummary = usesRotation ? pendingRotation(after: resolved) : nil
        let strength = strengthTargetMet ? nil : resolved.routine ?? plannedRoutine(record: record)
        heroTrainingAction = trainingAction(
            strength: strengthDone ? nil : strength,
            strengthRest: resolved.postponed || (assignment != nil && assignment?.routineID == nil),
            runs: activeRuns.filter { $0.completion == nil }, priority: goal?.effectivePriority ?? .balanced,
            trainedToday: training.hasTrained,
            strengthPlanned: !strengthDone && assignment?.routineID != nil
        )
        loadDeloadFollowUp(profile: profile, snapshot: snapshot, now: now)
        if !strengthDone, !restLoggedToday, !record.runReadFailed, !snapshot.localReadFailed {
            let runs = RunDeduplication.resolve(snapshot.runOriginals, choices: choices.runs).runs.map(\.activity)
            if usesRotation, !resolved.swapped, !resolved.postponed, strength != nil, let rotation {
                loadRotationDecision(rotation, runs: runs, record: record, profile: profile, now: now)
            }
            if rotationDecision == nil, !training.hasTrained || assignedRoutine != nil {
                liftRunContext = liftRun(runs, record: record, profile: profile, now: now)
            }
        }
        updateCompletedSessions(record: record, runs: activeRuns, lift: assignment, profile: profile, now: now)
        updateMovement(
            snapshot, today: today, now: now, profile: profile,
            schedule: .init(strength: assignment,
                            routine: scheduledStrengthToday?.status == nil ? assignedRoutine : nil,
                            exercises: record.exercises, runs: activeRuns)
        )
        guard !strengthTargetMet, assignment == nil || assignedRoutine != nil,
              readiness.level == .amber || liftRunContext != nil && readiness.level != .red,
              symptomAdvice == nil,
              workouts != nil, !snapshot.sessionsFailed,
              !strengthDone, !training.hasTrained || assignedRoutine != nil else { return }
        if assignment == nil, activeRuns.contains(where: { $0.purpose == .race && $0.completion == nil }) { return }
        loadStrengthOption(
            today: today, now: now, assignedRoutine: assignedRoutine, snapshot: snapshot
        )
    }

    private func plannedRoutine(record: TrainingRecord) -> Routine? {
        guard let slot = recentWorkouts?.planned else { return nil }
        return record.routines.first { $0.id.uuidString == slot.id }
    }

    private func resetRecentPrompts() {
        runPainPrompt = nil
        runEffortPrompt = nil
        deloadFollowUp = nil
        postMarathonReturnAssessment = nil
    }

    private func trainingAction(
        strength: Routine?, strengthRest: Bool, runs: [PlannedRun], priority: DisciplinePriority,
        trainedToday: Bool, strengthPlanned: Bool
    ) -> NextAction {
        if runs.contains(where: { $0.purpose == .race }) { return .reviewRun }
        let hasScheduledRun = runs.contains { $0.purpose != .rest }
        // Only a dated session still to do justifies a second one; an optional run or the next rotation does not.
        if trainedToday, !hasScheduledRun, !strengthPlanned { return .trainedToday }
        let runAction: NextAction? = if let option = runningOption, option.offersEasyRun,
                                        hasScheduledRun || hasRunningGoal || option.suggestedMinutes != nil {
            .runEasy(minutes: option.suggestedMinutes)
        } else if hasScheduledRun {
            .reviewRun
        } else {
            nil
        }
        if let runAction, priority == .running, hasScheduledRun { return runAction }
        if let strength, !strengthRest, !trainedToday || strengthPlanned { return .startStrength(strength) }
        if let runAction, hasScheduledRun || (!strengthRest && !strengthTargetMet) { return runAction }
        if strengthTargetMet || strengthRest || runs.contains(where: { $0.purpose == .rest }) { return .rest }
        return .train
    }

    private func loadWorkoutContext(
        today: CalendarDay, profile: AthleteProfile?, record: TrainingRecord, plannedRoutine: Routine?, now: Date,
        sessionsAvailable: Bool
    ) {
        guard workouts != nil else {
            recentWorkouts = nil
            updateStrengthChoices()
            return
        }
        let recent = record.sessions.filter { $0.startedAt <= now }
        if chosenWorkout?.day != today { chosenWorkout = nil }
        recentWorkouts = WorkoutContext(
            sessions: recent, catalog: record.exercises, settings: record.settings,
            rotation: StrengthPlanningAssessment.InferredRotation.next(
                in: TrainingRecord(
                    sessions: recent, exercises: record.exercises, settings: record.settings,
                    routines: record.routines, runs: []
                ), adjustments: profile?.rotationAdjustments ?? [], now: now,
                sessionsAvailable: sessionsAvailable, calendar: calendar
            ),
            planned: plannedRoutine.map { SessionRotation.Slot(id: $0.id.uuidString, name: $0.name) },
            recent: SessionRotation.recentWorkouts(in: recent), routine: plannedRoutine,
            prescriptionSessions: record.sessions.filter {
                $0.startedAt >= now.addingTimeInterval(-ProgressionTargets.historyWindow) && $0.startedAt <= now
            },
            adjustment: PlanWeekAdjustment.current(blocks: profile?.declaredBlocks ?? [], today: today,
                                                   calendar: calendar)?.adjustment,
            effortScale: profile?.effortScale ?? .rpe
        )
        updateStrengthChoices()
    }

    /// Asks every source for access (the Apple Health permission sheet), then reloads.
    public func connectHealth(now: Date = .now) async {
        accessError = nil
        for source in sources {
            do {
                try await source.requestAccess()
            } catch {
                accessError = L10n.format(
                    "{1} could not ask for permission: {2}", source.kind.displayName, error.localizedDescription
                )
            }
        }
        await load(now: now)
    }
}
