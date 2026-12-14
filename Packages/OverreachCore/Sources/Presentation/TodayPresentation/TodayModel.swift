import Analytics
import Domain
import Foundation
import Observation
import PresentationKit
import TrainingServices

/// One reason behind the readiness light, with the strength of its evidence.
public struct ReadinessLine: Hashable, Sendable {
    public let text: String
    public let kind: ReadinessObservation.Kind
    public let evidence: String
    public let source: URL?
    /// "Learn more" for this reason (ADR-0030); often empty.
    public let readings: [Reading]
}

/// State and actions of the Today screen (ADR-0003, ADR-0014): dependencies come in as `Domain` protocols, the
/// view only reads state and calls actions.
@MainActor
@Observable
public final class TodayModel {
    public private(set) var metrics: DailyMetrics?
    /// The last 7 days (today included), merged across sources, oldest first. Days without data are left out.
    public private(set) var week: [DailyMetrics] = []
    /// The week plus the week before it, so readings before an early race in the week can be compared.
    private var recentNights: [DailyMetrics] = []
    public private(set) var readiness = Readiness(level: .unknown, reasons: [.missingData])
    public private(set) var isLoading = false
    /// Sources that failed during the last load. The screen still shows whatever the others returned.
    public private(set) var failedSources: [DataSourceKind] = []
    /// Why each failed source failed (the system's own message), so the screen can say more than "failed".
    private var failureReasons: [DataSourceKind: String] = [:]
    private var dismissedSourceWarningSignature: String?
    private let saveDismissedSourceWarningSignature: @MainActor (String?) -> Void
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
    private var weekProgress: WeekProgress?
    private var completedWeekSessions: [TodayCompletedSession] = []
    private var plannedWeekOccurrences: [TodayPlannedOccurrence] = []
    private var strengthTargetMet = false
    private var calendarWeekStrengthTargetMet = false
    /// How long today's planned routine usually takes, from its last completed session.
    private var usualStrengthMinutes: Int?
    /// Set by `answerQuickCheckIn(_:)` when the answer calls for the full check-in; the next answer resets it.
    public internal(set) var quickCheckInNeedsDetails = false
    private var recentRunPain = false
    public private(set) var recentTrainingDays: [RecentTrainingDay] = []
    public private(set) var scheduledStrengthToday: ScheduledTrainingRow?
    private var pendingBlockStrength: PendingBlockStrength?
    private var rotationSummary: String?
    public var pendingRotationSummary: String? { showsTrainingGuidance ? rotationSummary : nil }
    public private(set) var scheduledRunsToday: [ScheduledTrainingRow] = []
    public private(set) var strengthOption: StrengthOption?
    private var optionalExtraCandidates: [OptionalRoutineExtra] = []
    /// The running block's optional routines (skill, mobility) as extras to start, shown inside the plan card
    /// (no block of their own: the budget is full). Empty when today calls for rest:
    /// a symptom precaution, a red light or rest logged.
    public var optionalRoutineExtras: [OptionalRoutineExtra] {
        guard !isLoading, !restLoggedToday, symptomAdvice == nil, readiness.level != .red,
              nextAction != .rest, nextAction != .restLogged else { return [] }
        return optionalExtraCandidates
    }
    public private(set) var runningOption: RunningOption?
    public private(set) var runLinkSuggestions: [RunLinkSuggestion] = []
    /// A recorded run to ask about pain, for goals that aim for pain-free running.
    public private(set) var runPainPrompt: RunPainPrompt?
    public private(set) var runEffortPrompt: RunEffortPrompt?
    /// Neutral comparison of confirmed repeat easy-run effort, shown only without symptom precautions.
    public private(set) var easyRunEffortContext: String?
    public private(set) var deloadFollowUp: DeloadFollowUpCard?
    private var keptPlannedRunDay: CalendarDay?
    /// Rest days of the projected strength rotation scored as run windows, from today to the end of the cycle.
    private var runWindows: [RunWindow] = []
    private var runProgression: RunWalkProgression.Result?
    private var dismissedRunOfferDay: CalendarDay?
    private var hasRunningGoal = false
    public let rotationFeedback: RotationFeedback
    private var rotationDecision: TodayRotationDecision?
    private var legResponseRelevant = false
    private var liftRunContext: LiftRunContext?

    private struct LiftRunContext {
        let run: RunActivity
        let carryover: RunCarryover.Assessment
        let previousLegs: RotationProjection.Session?
        let now: Date
    }
    private var rotationSwapRoutine: Routine?
    private var nameBasedRotationRoutine: UUID?
    private var dismissedRotationDay: CalendarDay?
    private let saveDismissedRotationDay: @MainActor (CalendarDay) -> Void
    public private(set) var isAcceptingRotation = false
    public private(set) var rotationSaveError: String?
    private var heroTrainingAction: NextAction = .train
    /// A deload proposal (training reinforced by recovery, `deload-recovery-signals`) or the deload week in progress.
    public private(set) var deloadAdvice: DeloadAdvice?
    /// The next session with the deload applied, when the app knows which session comes next.
    public private(set) var deloadSession: DeloadSessionPreview?
    /// Workouts the athlete can say they will do next, when there is no plan (most recent first, or rotation order).
    public private(set) var strengthChoices: [StrengthChoice] = []
    /// What the app knows about the next session: the detected rotation, or that it cannot tell.
    public private(set) var strengthChoiceNote: String?
    private var recentWorkouts: WorkoutContext?
    private var strengthInputs: StrengthInputs?
    private var optionalStrengthDay: CalendarDay?
    private var chosenWorkout: (day: CalendarDay, id: String)?
    private var trainingReadFailed = false
    private var activeLoad: UUID?
    private var loadedDay: CalendarDay?
    /// Today was marked as a deliberate rest (ADR-0041, rule 7).
    public private(set) var restLoggedToday = false
    /// Tomorrow's planned session, for the calm confirmation after logging rest.
    private var tomorrowSessions: [TodayDone.NextSession] = []
    private var completedSessions: [TodayDone.Session] = []
    /// Whether a Garmin account is connected (ADR-0022).
    public private(set) var isGarminConnected = false
    /// What the record holds, for the sections that need data (ADR-0041, rule 6).
    private var recoveryReadingCount = 0
    private var loggedSessionCount = 0
    private var loggedRunCount = 0
    /// The person said they use a Garmin (first-run setup).
    private var wearsGarmin = false
    public var showsTrainingGuidance: Bool { fuellingGuidance?.needsClinician != true }

    /// Steps and walks against the usual day (ADR-0010): spikes, very low days and recovery walks.
    public var movementNotes: [MovementNote] {
        guard showsTrainingGuidance else { return [] }
        guard let now = movementNow,
              let day = calendar.dateInterval(of: .day, for: now) else { return movementAdvice }
        let summary = MovementNote.dogWalkSummary(
            walks: movementWalks, answers: companionAnswers.values, routine: movementRoutine,
            during: day, format: format
        )
        return movementAdvice + (summary.map { [$0] } ?? [])
    }

    private var movementAdvice: [MovementNote] = []
    /// A soft "good day for an easy run" on a rest day with a good window. `nil` when anything holds a run back
    /// (red light, symptoms, a run or session already done, legs just worked) or the athlete said "Not today".
    public var runOffer: RunOffer? {
        guard showsTrainingGuidance, let today = loadedDay, dismissedRunOfferDay != today,
              runningOption?.offersEasyRun == true,
              scheduledRunsToday.isEmpty, scheduledStrengthToday == nil, doneToday == nil else { return nil }
        return RunOffer.make(.init(
            windows: runWindows, today: today, routine: movementRoutine, companionSlots: runCompanionSlots,
            progression: runProgression, calendar: calendar, format: format
        ))
    }

    private var runCompanionSlots: RunCompanionSlots? {
        guard movementRoutine.hasDog else { return nil }
        let answers: [(day: CalendarDay, withDog: Bool)] = dogRunCandidates.compactMap { run in
            let activity = run.activity
            guard let answer = dogRunAnswers.answer(for: .init(activity), linked: run.match) else { return nil }
            return (CalendarDay(activity.startedAt, calendar: calendar), answer)
        }
        return RunCompanionSlots(answers: answers, calendar: calendar)
    }

    /// "Not today": hides the run offer for the rest of the day, also after a relaunch. Only the day is kept, on
    /// the device; nothing is counted.
    public func dismissRunOffer() {
        guard let day = loadedDay else { return }
        dismissedRunOfferDay = day
        saveDismissedRunOfferDay(day)
    }

    /// The adjustment shares the secondary action slot under the hero.
    public var rotationOffer: TodayRotationOffer? {
        guard let loadedDay, dismissedRotationDay != loadedDay, rotationCanBeShown else { return nil }
        return rotationDecision?.offer
    }

    public var rotationExplanation: [String] {
        if strengthInputs?.assignedRoutine != nil { return strengthRunAdvice }
        guard dismissedRotationDay != loadedDay, rotationCanBeShown else { return [] }
        return rotationDecision?.explanation ?? []
    }

    private var rotationCanBeShown: Bool {
        guard !isLoading, symptomAdvice == nil else { return false }
        if case .startStrength = nextAction { return true }
        return false
    }

    public var heroRotationFeedbackKind: RotationFeedback.Kind? {
        switch nextAction {
        case .checkIn where shouldAskLegResponse:
            return .warmUpQuestion
        case let .startStrength(routine) where checkIn?.legResponse == .heavy && rotationCap(for: routine) != nil:
            return .cap
        default:
            return nil
        }
    }

    public func recordRotationFeedbackShown(_ kind: RotationFeedback.Kind) {
        guard let loadedDay, rotationOffer?.kind == kind || heroRotationFeedbackKind == kind else { return }
        rotationFeedback.shown(kind, on: loadedDay)
    }

    public func recordWarmUpQuestionSaved(_ sheet: CheckInModel) {
        guard sheet.legResponseQuestionTitle != nil, let response = sheet.legResponse else { return }
        let choice: RotationFeedback.Choice = switch response {
        case .normal, .heavy, .limited: .answered
        case .notWarmedUp, .skipped: .skipped
        }
        rotationFeedback.chose(choice, for: .warmUpQuestion, on: sheet.day)
    }

    public func recordRotationCapStarted() {
        guard let loadedDay, heroRotationFeedbackKind == .cap else { return }
        rotationFeedback.chose(.accepted, for: .cap, on: loadedDay)
    }

    public func rotationFeedbackDate(_ day: CalendarDay) -> String {
        day.startDate(in: calendar).formatted(.dateTime.locale(format.locale).year().month().day())
    }

    public func dismissRotation() {
        guard let offer = rotationOffer, !isAcceptingRotation, let loadedDay else { return }
        rotationFeedback.chose(.keptPlan, for: offer.kind, on: loadedDay)
        dismissedRotationDay = loadedDay
        rotationSaveError = nil
        saveDismissedRotationDay(loadedDay)
        dismissPendingPrompt()
    }

    /// Saves before starting the replacement. A postponement leaves today free.
    public func acceptRotation() async -> Routine? {
        guard let offer = rotationOffer, !isAcceptingRotation, let decision = rotationDecision,
              var adjustment = decision.suggestion.adjustment, let profiles else { return nil }
        isAcceptingRotation = true
        rotationSaveError = nil
        defer { isAcceptingRotation = false }
        let routine = rotationSwapRoutine
        adjustment.swapDay = decision.partner?.day
        adjustment.carryover = decision.carryover.level
        if case .postpone = adjustment.kind {
            adjustment.postponedSlotID = decision.next.slot.id
        }
        do {
            var profile = try await profiles.profile()
            profile.record(adjustment)
            try await profiles.save(profile)
        } catch {
            rotationSaveError = L10n.text("Could not save the rotation change. Try again.")
            return nil
        }
        rotationFeedback.chose(.accepted, for: offer.kind, on: decision.suggestion.day)
        await load(now: decision.now)
        return routine
    }

    public func rotationRPECap(for routine: Routine) -> Double? {
        rotationCap(for: routine)?.maximumRPE
    }

    public func rotationCap(for routine: Routine) -> RotationAdjustment.Outcome? {
        guard rotationCanBeShown, heroTrainingAction == .startStrength(routine), let rotationDecision,
              case let .keepCapped(maxRPE) = rotationDecision.suggestion.action else { return nil }
        return .init(action: .capped, carryover: rotationDecision.carryover.level,
                     reason: rotationDecision.suggestion.reasons.first, maximumRPE: maxRPE)
    }

    public func startsFromRotationHistory(_ routine: Routine) -> Bool {
        nameBasedRotationRoutine == routine.id
    }

    /// "With Nanoq?" for the latest recent walk nobody has answered yet.
    public var dogWalkQuestion: DogWalkQuestion? {
        guard let now = movementNow else { return nil }
        return DogWalkQuestion.next(
            walks: movementWalks, answers: companionAnswers.values, routine: movementRoutine, now: now,
            in: .init(calendar: calendar, format: format)
        )
    }
    private let companionAnswers: DogWalkAnswers

    /// "With Nanoq?" for the newest completed, unanswered run in the last two days.
    public var dogRunQuestion: DogRunQuestion? {
        guard let now = movementNow, let routine = questionProfile?.walkingRoutine else { return nil }
        return DogRunQuestion.next(runs: dogRunCandidates, answers: dogRunAnswers, routine: routine, now: now,
                                   in: .init(calendar: calendar, format: format))
    }
    private let dogRunAnswers: DogRunAnswers
    private var dogRunCandidates: [RunDeduplication.CombinedRun] = []

    /// A profile question that moved out of onboarding (ADR-0041, rule 5), when its answer would change a
    /// recommendation and the field is empty.
    public var profileQuestion: ProfileQuestionCard? {
        guard let today = loadedDay, let now = movementNow, let profile = questionProfile else { return nil }
        let since = now.addingTimeInterval(-Double(ProfileQuestion.walkWindowDays) * 86_400)
        let facts = ProfileQuestion.Facts(
            profile: profile,
            hasRecoveryReadings: has { $0.hrvRMSSDMs ?? $0.hrvSDNNMs ?? $0.restingHeartRate },
            recentWalks: movementWalks.filter { $0.start >= since && $0.start <= now }.count
        )
        return ProfileQuestion.next(facts, today: today, log: profileQuestions)?.card
    }

    /// Saves one answer to the profile and never asks that question again. Returns false if it could not be saved.
    @discardableResult
    public func answerProfileQuestion(_ answer: String) async -> Bool {
        guard let question = profileQuestion?.question, let profiles else { return false }
        let wasPending = pendingPrompt == .profileQuestion
        do {
            let stored = try await profiles.profile()
            if let updated = question.apply(answer: answer, to: stored) {
                try await profiles.save(updated)
                questionProfile = updated
            }
        } catch {
            return false
        }
        profileQuestions.answer(question)
        if wasPending { dismissPendingPrompt() }
        return true
    }

    /// "Later": the question comes back tomorrow.
    public func postponeProfileQuestion() {
        guard let question = profileQuestion?.question, let today = loadedDay else { return }
        let wasPending = pendingPrompt == .profileQuestion
        profileQuestions.postpone(question, on: today)
        if wasPending { dismissPendingPrompt() }
    }

    private let profileQuestions: ProfileQuestionLog
    private var questionProfile: AthleteProfile?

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
    private let saveDismissedRunOfferDay: @MainActor (CalendarDay) -> Void
    private var movementWalks: [WalkBout] = []
    private var movementRoutine = WalkingRoutine()
    private var movementNow: Date?
    private var usualSteps: Double?

    private let recordLoader: TrainingRecordLoader
    private let activityMatchChoices: @MainActor () -> ActivityMatchChoices
    private let sources: [any MetricsSource]
    private let garmin: (any GarminAccount)?
    private let profiles: (any ProfileRepository)?
    private let bodyMass: (any BodyMassSource)?
    /// Menstrual events and tracking mode of the last load, for phase-aware baselines (`cycle-phase-baselines`).
    private var cycleContext: CycleContext?
    private let checkIns: (any CheckInRepository)?
    private let backup: (any BackupService)?
    private let workouts: (any WorkoutRepository)?
    private let readinessSettings: ReadinessRules.Settings
    private let calendar: Calendar
    private var format: Format

    // MARK: Screen state

    public enum WorkoutContinuation: Equatable {
        case resume(String), reviewDraft
    }

    public enum NextAction: Equatable {
        case continueWorkout(WorkoutContinuation)
        case startStrength(Routine)
        case runEasy(minutes: Int?)
        case reviewRun
        case loading, rest, restLogged, trainedToday, checkIn, deload, retry, connectHealth, connectGarmin, train

        public var title: String? {
            switch self {
            case .loading: nil
            case .continueWorkout(.resume): L10n.text("Resume workout")
            case .continueWorkout(.reviewDraft): L10n.text("Review saved workout")
            case let .startStrength(routine): L10n.format("Start {1}", routine.name)
            case let .runEasy(minutes?):
                L10n.format("Run {1} min easy", String(minutes))
            case .runEasy(nil): L10n.text("Run easy")
            case .reviewRun: L10n.text("Review today's run")
            case .rest: L10n.text("Rest today")
            case .restLogged: L10n.text("Undo rest")
            case .trainedToday: L10n.text("Log another workout")
            case .checkIn: L10n.text("Check in")
            case .deload: DeloadProposalText.start(steadier: false)
            case .retry: L10n.text("Try again")
            case .connectHealth: L10n.text("Connect Apple Health")
            case .connectGarmin: L10n.text("Connect your Garmin")
            case .train: L10n.text("Open Train")
            }
        }
    }

    public func nextAction(continuing workout: WorkoutContinuation?) -> NextAction {
        guard symptomAdvice == nil else { return nextAction }
        return workout.map(NextAction.continueWorkout) ?? nextAction
    }

    public var heroTitle: String {
        if let symptomAdvice { return symptomAdvice }
        return switch nextAction {
        case .restLogged: L10n.text("Rest logged. Recovery is training too.")
        case .rest where calendarWeekStrengthTargetMet && heroTrainingAction == .rest && readinessLevel != .red:
            L10n.text("Weekly strength goal complete.")
        case .trainedToday: L10n.text("You've trained today. Recovery is part of the plan.")
        case .checkIn where shouldAskLegResponse: CheckInModel.warmupQuestion
        case let .startStrength(routine) where checkIn?.legResponse == .heavy && rotationRPECap(for: routine) != nil:
            L10n.text("Keep today's lift lighter.")
        case .startStrength where readinessLevel == .green && offeredBlockStrength != nil:
            L10n.text("Strength pending this week")
        default: readinessAdvice
        }
    }

    /// Clinical and pain guidance have their own cards and always take precedence.
    public var whyHeading: String? {
        guard showsTrainingGuidance, symptomAdvice == nil, !isLoading else { return nil }
        switch nextAction {
        case .loading: return nil
        case .deload:
            if case let .proposed(explanation) = deloadAdvice?.state { return explanation.summary }
            return nextAction.title
        case .rest where readinessLevel != .red: return L10n.text("Rest today")
        case .checkIn, .connectHealth, .connectGarmin, .retry: return nextAction.title
        default: return heroTitle
        }
    }

    /// The readings behind the reasons, each once, in the order the reasons are listed.
    public var furtherReadings: [Reading] {
        var seen = Set<Reading>()
        return readinessLines.flatMap(\.readings).filter { seen.insert($0).inserted }
    }

    public var heroReason: String {
        if let guidance = fuellingGuidance, !guidance.needsClinician, symptomAdvice == nil {
            return guidance.message + "\n" + guidance.disclaimer
        }
        if let pain = painGuidance, pain.needsEmergencyCare { return pain.body }
        if let warning = symptomUrgencyDetail { return warning }
        if fuellingGuidance?.needsClinician == true { return HealthAdviceText.disclaimer }
        if let pain = painGuidance, symptomAdvice == pain.title { return pain.body }
        if readiness.reasons.contains(where: \.advisesSkippingTraining) {
            return readiness.reasons.first.map { text(for: $0) } ?? ""
        }
        if checkIn?.legResponse == .limited { return L10n.text("Your legs don't move as usual.") }
        if nextAction == .restLogged || nextAction == .trainedToday, !tomorrowSessions.isEmpty {
            let titles = tomorrowSessions.map { [$0.title, $0.detail].compactMap { $0 }.joined(separator: " · ") }
            return L10n.format("Tomorrow: {1}", titles.joined(separator: " · "))
        }
        if let pain = painGuidance { return pain.reason }
        if shouldAskLegResponse { return L10n.text("You ran recently and your next lift works your legs.") }
        if rotationCanBeShown, let reason = rotationDecision?.legResponseReason { return reason }
        if let pending = offeredBlockStrength {
            let row = PendingBlockStrengthRow(pending, calendar: calendar, locale: format.locale)
            return row.hasWindow
                ? L10n.format("{1} can be done {2}.", row.title, row.dateRange)
                : L10n.format("{1} is pending for the block week {2}.", row.title, row.dateRange)
        }
        return readinessSummary ?? readiness.reasons.first.map { text(for: $0) }
            ?? L10n.text("No recovery signals call for reducing training today.")
    }

    private var offeredBlockStrength: PendingBlockStrength? {
        guard case let .startStrength(routine) = nextAction, pendingBlockStrength?.routine.id == routine.id
        else { return nil }
        return pendingBlockStrength
    }

    public var doneToday: TodayDone? {
        switch nextAction {
        case .restLogged:
            TodayDone(title: L10n.text("Rest logged"), sessions: [], tomorrow: tomorrowSessions)
        case .trainedToday:
            TodayDone(title: completedSessions.first?.title ?? heroTitle, sessions: completedSessions,
                      tomorrow: tomorrowSessions)
        default:
            nil
        }
    }

    public func primaryActionTitle(continuing workout: WorkoutContinuation? = nil) -> String? {
        if fuellingGuidance?.needsClinician == true { return nil }
        if workout == nil, nextAction == .deload, case let .proposed(explanation) = deloadAdvice?.state {
            return DeloadProposalText.start(steadier: explanation.lifeStress == .reported)
        }
        return nextAction(continuing: workout).title
    }

    /// Orders existing actions for the first viewport.
    public var nextAction: NextAction {
        let action = baseAction
        return action == .rest && restLoggedToday && fuellingGuidance?.needsClinician != true ? .restLogged : action
    }

    private var baseAction: NextAction {
        guard loadedDay != nil else { return .loading }
        if symptomAdvice != nil { return .rest }
        if showsCheckIn, suggestedContextQuestion != nil { return .checkIn }
        if readinessLevel == .red { return .rest }
        if case .proposed = deloadAdvice?.state { return .deload }
        if shouldAskLegResponse { return .checkIn }
        if readinessLevel == .amber { return heroTrainingAction }
        if showsSourceWarning, readinessLevel == .unknown { return .retry }
        if showsConnectGarmin, !showsMetrics { return .connectGarmin }
        if showsConnectHealth, !showsMetrics { return .connectHealth }
        if readinessLevel == .unknown, showsCheckIn, checkIn == nil { return .checkIn }
        if readinessLevel == .green { return heroTrainingAction }
        return .train
    }

    /// The single prompt under the hero. Fixed at each load: answering or dismissing one reveals the next on the next
    /// load, not at once.
    public var pendingPrompt: TodayPrompt? { pendingPrompt(continuing: nil) }

    public private(set) var weekReplanReason: String?
    public private(set) var postMarathonReturnAssessment: PostMarathonReturn.Assessment?

    /// While a workout is in progress the hero continues it, so no strength offer is made.
    public func pendingPrompt(continuing workout: WorkoutContinuation?) -> TodayPrompt? {
        guard promptHandledLoad != activeLoadCount else { return nil }
        return TodayPrompt.next(promptFacts(continuing: workout))
    }

    private func promptFacts(continuing workout: WorkoutContinuation?) -> TodayPrompt.Facts {
        var facts = TodayPrompt.Facts()
        facts.rotationOffer = workout == nil && rotationOffer != nil
        facts.runPain = runPainPrompt != nil
        facts.runEffort = runEffortPrompt != nil
        facts.runOffer = runOffer != nil
        facts.weekReplan = weekReplanReason != nil
        facts.postMarathonReturn = postMarathonReturnAssessment != nil
        guard showsReadinessCard else { return facts }
        facts.sourceFailure = showsSourceWarning || trainingReadNote != nil
        if symptomAdvice == nil, case .confirmBreak = deloadAdvice?.state { facts.confirmBreak = true }
        facts.checkIn = showsCheckIn
        facts.deloadFollowUp = workout == nil && symptomAdvice == nil && readiness.level != .red
            && !restLoggedToday && deloadFollowUp != nil
        facts.connectHealth = showsConnectHealth
        facts.connectGarmin = showsConnectGarmin
        facts.dogRun = dogRunQuestion != nil
        facts.dogWalk = dogWalkQuestion != nil
        facts.profileQuestion = profileQuestion != nil
        facts.shownByPrimary = switch nextAction {
        case .retry: .sourceFailure
        case .checkIn: .checkIn
        case .connectHealth: .connectHealth
        case .connectGarmin: .connectGarmin
        default: nil
        }
        return facts
    }

    /// The blocks Today may stack (ADR-0041, rule 3). Everything else lives on a pushed screen.
    public enum Block: Hashable, Sendable { case hero, scheduledPlan, pendingPrompt, linkRow }

    /// The most blocks Today shows at once.
    public static let blockBudget = 4

    public var visibleBlocks: [Block] { visibleBlocks(continuing: nil) }

    public func visibleBlocks(continuing workout: WorkoutContinuation?) -> [Block] {
        guard showsTrainingGuidance else { return [.hero, .linkRow] }
        var blocks: [Block] = [.hero]
        if yourWeek != nil || scheduledStrengthToday != nil || !scheduledRunsToday.isEmpty
            || !optionalRoutineExtras.isEmpty {
            blocks.append(.scheduledPlan)
        }
        if pendingPrompt(continuing: workout) != nil { blocks.append(.pendingPrompt) }
        if !links.isEmpty { blocks.append(.linkRow) }
        return blocks
    }

    /// The routes from Today to level 2, in order: Why · Other options · Recovery · History. Recovery and
    /// History appear when there is data behind them; with none, there are no links.
    public enum Link: Equatable, Sendable { case why, otherOptions, recovery, history }

    public private(set) var newSectionHints: [String] = []
    private let sectionHints: SectionHints

    public var sectionHintCandidates: [SectionHints.Section]? {
        guard loadedDay != nil, !isLoading, !showsSourceWarning, !trainingReadFailed else { return nil }
        return links.compactMap {
            switch $0 {
            case .recovery: .recovery
            case .history: .history
            case .why, .otherOptions: nil
            }
        }
    }

    public func updateSectionHints() {
        guard let candidates = sectionHintCandidates else { return }
        let hints = sectionHints.update(candidates, on: .today)
        if !hints.isEmpty { newSectionHints = hints }
    }

    public var links: [Link] {
        if fuellingGuidance != nil && !showsTrainingGuidance { return [.why] }
        if fuellingGuidance != nil && recoveryReadingCount == 0 && loggedSessionCount == 0 && loggedRunCount == 0 {
            return [.why]
        }
        guard showsReadinessCard else { return [] }
        let showsRecovery = SectionAvailability.recovery(readings: recoveryReadingCount)
        let showsHistory = SectionAvailability.history(sessions: loggedSessionCount, runs: loggedRunCount)
        // With no data at all Today is the hero and the way to connect a source, nothing else.
        guard showsRecovery || showsHistory else { return [] }
        var links: [Link] = [.why]
        if showsOtherOptions { links.append(.otherOptions) }
        if showsRecovery { links.append(.recovery) }
        if showsHistory { links.append(.history) }
        return links
    }

    /// The Options screen: one card per alternative, in the order run, lift, compare.
    public var optionCards: [TodayOptionCard] {
        guard showsTrainingGuidance else { return [] }
        var cards: [TodayOptionCard] = []
        if let option = runningOption, option.isOptional { cards.append(.run(option)) }
        if canRequestStrengthOption { cards.append(.lift) }
        if showsScheduledStrengthExample { cards.append(.compareLift) }
        return cards
    }

    /// Alternatives to the hero: an optional run or an easy strength session.
    public var showsOtherOptions: Bool {
        showsTrainingGuidance
            && (runningOption?.isOptional == true || canRequestStrengthOption || showsScheduledStrengthExample)
    }

    /// Hides the prompt until the next load.
    public func dismissPendingPrompt() { promptHandledLoad = activeLoadCount }
    private var activeLoadCount = 0
    private var promptHandledLoad = -1

    public var readinessLevel: ReadinessLevel { showsTrainingGuidance ? readiness.level : .red }
    public var readinessTitle: String {
        showsTrainingGuidance ? readiness.level.displayName : FuellingGuidance.clinicianMessage
    }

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

    /// Reported symptoms govern training suggestions independently of the readiness colour.
    public var symptomAdvice: String? {
        if let painGuidance, painGuidance.needsEmergencyCare { return painGuidance.title }
        if readiness.reasons.contains(.exerciseWarningSigns) {
            return L10n.text("Skip training and seek medical advice before returning to exercise.")
        }
        if fuellingGuidance?.needsClinician == true { return FuellingGuidance.clinicianMessage }
        if let painGuidance, painGuidance.needsCareToday { return painGuidance.title }
        if readiness.reasons.contains(.runningPainLimitsTraining) {
            return L10n.text("Skip today's session and reassess the pain before running again.")
        }
        if readiness.reasons.contains(.markedSick) {
            return L10n.text("Rest today. Ease back into training once you feel well again.")
        }
        if readiness.reasons.contains(.symptomsLimitTraining) {
            return L10n.text("Skip training today and reassess how you feel.")
        }
        if let painGuidance, painGuidance.emphasis != .calm { return painGuidance.title }
        if checkIn?.legResponse == .limited {
            return L10n.text("Leave the leg session pending today.")
        }
        return nil
    }

    /// The warning check-in groups different symptoms. The emergency instruction is conditional.
    public var symptomUrgencyDetail: String? {
        guard readiness.reasons.contains(.exerciseWarningSigns) else { return nil }
        return L10n.text(
            "If chest discomfort is persistent or you are having severe trouble breathing, "
                + "seek emergency help now."
        )
    }

    public var symptomAdviceNotice: String? {
        symptomAdvice == nil ? nil : HealthAdviceText.disclaimer
    }

    /// Why the light has its colour, each reason with its evidence level.
    public var readinessLines: [ReadinessLine] {
        readiness.reasons.map { reason in
            let evidence = ReadinessRules.evidence(for: reason)
            let source = ReadinessRules.evidenceURL(for: reason)
            return ReadinessLine(
                text: text(for: reason), kind: observationKind(for: reason),
                evidence: evidence.level.displayName, source: source,
                // The research source already has its own link.
                readings: FurtherReading.readings(for: evidence).filter { $0.url != source }
            )
        }
    }

    public var hrvCoverageNote: String? {
        guard let coverage = readiness.hrvCoverage else { return hrvSkippedNote }
        guard !coverage.canCompare else { return nil }
        let series = coverage.metric?.seriesLabel ?? L10n.text("HRV")
        if coverage.baselineReadings < coverage.minimumBaselineReadings {
            return L10n.format(
                "Still building your usual HRV range ({1}: {2} of {3} comparable readings needed).",
                series, String(coverage.baselineReadings), String(coverage.minimumBaselineReadings)
            )
        }
        return L10n.format(
            "Too few comparable HRV readings ({1}) in the last {2} days ({3} available, {4} needed).",
            series, String(coverage.recentDays), String(coverage.recentReadings), String(coverage.minimumRecentReadings)
        )
    }

    /// Why no HRV series was judged when none had a usable reading in the recent window (ADR-0032).
    private var hrvSkippedNote: String? {
        guard let input = readiness.hrvInput, case .hrv(let series?) = input.input else { return nil }
        switch input.status {
        case .stale:
            guard let latest = input.latestDay else { return nil }
            let style = Date.FormatStyle(locale: format.locale, calendar: calendar, timeZone: calendar.timeZone)
            return L10n.format(
                "HRV not used today: no recent reading ({1}). The latest was on {2}.",
                series.metric.seriesLabel, latest.startDate(in: calendar).formatted(style.day().month(.abbreviated))
            )
        case .outOfRange:
            return L10n.format(
                "HRV not used today: the recent readings ({1}) are outside the plausible range.",
                series.metric.seriesLabel
            )
        default:
            return nil
        }
    }

    public var showsReadinessDetails: Bool { !readiness.reasons.isEmpty || !readiness.inputs.isEmpty }
    public var showsReadinessCard: Bool { loadedDay != nil }

    public var readinessSummary: String? {
        guard let reason = readiness.reasons.first(where: { observationKind(for: $0) == .supporting }) else {
            return nil
        }
        if reason == .markedSick { return L10n.text("You marked yourself as sick in today's check-in.") }
        return text(for: reason)
    }

    public var readinessObservations: [ReadinessObservation] { explanation.observations }
    public var readinessSources: [ReadinessSourceDetail] { explanation.sources }

    private func observationKind(for reason: ReadinessReason) -> ReadinessObservation.Kind {
        if reason == .missingData { return .unavailable }
        if reason.isContext { return .context }
        if case .hrvBelowBaseline = reason, readiness.reasons.contains(.hrvMayReflectCycle) {
            return .context
        }
        return .supporting
    }
    public var readinessRaceComparison: String? { isLoading ? nil : explanation.raceComparison }

    public var readinessTrainingContext: ReadinessTrainingContext? { isLoading ? nil : explanation.trainingContext }

    private var explanation: ReadinessExplanation {
        ReadinessExplanation(
            readiness: readiness, nights: recentNights, plausibleHRV: readinessSettings.plausibleHRVMs,
            training: recentTrainingDays, calendar: calendar, format: format
        )
    }

    /// Recent workouts feed the readiness explanation, the deload and the strength option; History lists them.
    public var trainingReadNote: String? {
        trainingReadFailed ? L10n.text("Some recent workouts could not be loaded.") : nil
    }

    /// The check-in button only shows when check-ins can be stored.
    public var showsCheckIn: Bool { checkIns != nil }
    public var checkInButtonTitle: String {
        if let title = CheckInModel.title(for: suggestedContextQuestion) { return title }
        if shouldAskLegResponse { return CheckInModel.warmupQuestion }
        return checkIn == nil ? L10n.text("How do you feel today?") : L10n.text("Edit today's check-in")
    }

    public var shouldAskLegResponse: Bool {
        showsCheckIn && !isLoading && !restLoggedToday && hasWarmUpTarget
            && checkIn?.legResponse == nil && suggestedContextQuestion == nil
            && (readinessLevel == .green || readinessLevel == .amber)
            && symptomAdvice == nil
    }

    private var hasWarmUpTarget: Bool {
        if legResponseRelevant { return true }
        if strengthInputs?.assignedRoutine != nil {
            guard case .startStrength = heroTrainingAction else { return false }
        } else if !showsOptionalStrength {
            return false
        }
        // A non-torso session can change when the athlete reports a movement limit or heavy legs.
        guard let context = liftRunContext, let session = liftRunSession(at: context.now) else { return false }
        return context.carryover.level != .unknown && session.demand != .none
    }

    private var suggestedContextQuestion: CheckIn.Context.Question? {
        guard !isLoading, symptomAdvice == nil, checkIn?.context == nil, let loadedDay else { return nil }
        let yesterday = loadedDay.adding(days: -1, calendar: calendar)
        let trainedRecently = recentTrainingDays.contains { $0.id >= yesterday && !$0.workouts.isEmpty }
        if let question = ReadinessRules.contextQuestion(
            for: readiness, recentRunPain: recentRunPain, trainedRecently: trainedRecently
        ) { return question }
        // A deload that stress could explain waits for the athlete's answer (`deload-life-stress`).
        if case let .proposed(explanation) = deloadAdvice?.state, explanation.lifeStress == .unanswered {
            return .stress
        }
        return nil
    }

    /// "Energy 4/5 · Soreness 1/3", or "Sick" — what today's check-in said.
    public var checkInSummary: String? {
        guard let checkIn else { return nil }
        if checkIn.exerciseWarningSigns == true { return L10n.text("Symptoms to discuss with a clinician") }
        if checkIn.isSick { return L10n.text("Sick") }
        var parts: [String] = []
        if let energy = checkIn.energy { parts.append(L10n.format("Energy {1}/5", String(energy))) }
        if let soreness = checkIn.soreness { parts.append(L10n.format("Soreness {1}/3", String(soreness))) }
        switch checkIn.context?.answer == .yes ? checkIn.context?.question : nil {
        case .symptoms: parts.append(L10n.text("New symptoms affect training"))
        case .stress: parts.append(L10n.text("More stress than usual"))
        case .fatigue: parts.append(L10n.text("More fatigue than usual"))
        case .runningPain: parts.append(L10n.text("Running pain worsened or affected your stride"))
        case nil: break
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Days from `today` to the end of an accepted deload week.
    private func deloadDays(from today: CalendarDay) -> Set<CalendarDay> {
        guard case let .inProgress(lastDay, _)? = deloadAdvice?.state else { return [] }
        let last = CalendarDay(lastDay, calendar: calendar)
        var days: Set<CalendarDay> = []
        var day = today
        while day <= last, days.count < 14 {
            days.insert(day)
            day = day.adding(days: 1, calendar: calendar)
        }
        return days
    }

    /// The "Your week" card: this week's days, progress and today's session. `nil` without a plan or any training.
    public var yourWeek: TodayWeek? {
        let detail = strengthOption.map { option in
            [L10n.format("Exercises: {1}", option.exerciseRows.count), option.exerciseRows.first.map {
                "\($0.title) \($0.suggestion)"
            }].compactMap { $0 }.joined(separator: " · ")
        }
        return TodayWeek.make(
            weekProgress,
            today: .init(
                strength: scheduledStrengthToday, strengthDetail: detail?.isEmpty == false ? detail : nil,
                strengthMinutes: usualStrengthMinutes,
                runs: scheduledRunsToday, adjustedRun: runningOption?.adjustment,
                runWindowDays: Set(runWindows.lazy.filter { $0.quality != .avoid }.map(\.day))
            ),
            completedSessions: completedWeekSessions,
            plannedOccurrences: plannedWeekOccurrences,
            calendar: calendar, format: format
        )
    }

    /// The one-tap feeling scale of the check-in prompt, in the order and with the values the check-in stores.
    public var quickCheckIn: [ScaleOption] { quickCheckInOptions() }

    /// Saves the one-tap answer and reloads. When the answer changes the decision (`quickCheckInNeedsDetails`),
    /// the view opens the full check-in next.
    @discardableResult
    public func answerQuickCheckIn(_ answer: Int, now: Date = .now) async -> Bool {
        quickCheckInNeedsDetails = QuickCheckIn.needsDetails(answer, settings: readinessSettings)
        return await saveQuickCheckIn(answer, now: now)
    }

    /// The check-in sheet for today. After it saves, call `load()` to update the light.
    public func makeCheckInModel(now: Date = .now) -> CheckInModel? {
        guard let checkIns else { return nil }
        let today = CalendarDay(now, calendar: calendar)
        return CheckInModel(
            day: today, existing: checkIn?.day == today ? checkIn : nil, checkIns: checkIns, backup: backup,
            contextQuestion: loadedDay == today ? suggestedContextQuestion : nil,
            asksAboutLegResponse: loadedDay == today && shouldAskLegResponse,
            asksAboutDeviation: loadedDay == today && !isLoading && ReadinessRules.asksForDeviationCause(readiness)
        )
    }

    /// The signal tiles of the hero: at most three, chosen by `TodaySignal.signals`. Empty until a load finishes.
    public var signals: [TodaySignal] {
        guard showsTrainingGuidance else { return [] }
        return TodaySignal.signals(
            .init(
                today: loadedDay, metrics: metrics, nights: recentNights, readiness: readiness,
                load: deloadAdvice?.loadSignal, calendar: calendar, format: format
            )
        )
    }

    /// The level-2 Why screen. `readinessLines` stays available for VoiceOver and the Assistant context.
    public var why: TodayWhy {
        TodayWhy.make(
            .init(
                signals: .init(
                    today: loadedDay, metrics: metrics, nights: recentNights, readiness: readiness,
                    load: deloadAdvice?.loadSignal, calendar: calendar, format: format
                ),
                lines: readinessLines, trainingContext: readinessTrainingContext, sources: readinessSources,
                coverageNote: hrvCoverageNote, raceComparison: readinessRaceComparison
            )
        )
    }

    public var hrvMs: Double? { metrics?.hrvNightlyAverageMs }
    public var restingHeartRate: Double? { metrics?.restingHeartRate }
    /// Sleep in hours (stored in seconds).
    public var sleepHours: Double? { metrics?.sleepSeconds.map { $0 / 3_600 } }
    public var bodyBattery: Double? { metrics?.bodyBatteryHigh }
    public var steps: Double? { metrics?.steps.map(Double.init) }
    public var vo2Max: Double? { metrics?.vo2Max }
    public var stress: Double? { metrics?.averageStress }

    // A tile shows only when some connected source measures that metric: a value today or in the last 7 days. Without
    // an Apple Watch or Garmin there is no HRV tile at all, rather than an empty one.
    public var showsSleep: Bool { has(\.sleepSeconds) }
    public var showsHRV: Bool { has(\.hrvNightlyAverageMs) }
    public var showsRestingHeartRate: Bool { has(\.restingHeartRate) }
    public var showsSteps: Bool { has { $0.steps.map(Double.init) } }
    /// Body Battery and stress are Garmin's.
    public var showsBodyBattery: Bool { has(\.bodyBatteryHigh) }
    public var showsStress: Bool { has(\.averageStress) }
    public var showsVO2Max: Bool { has(\.vo2Max) }
    /// Whether any metric tile shows.
    public var showsMetrics: Bool {
        showsSleep || showsHRV || showsRestingHeartRate || showsSteps || showsBodyBattery || showsStress
            || showsVO2Max
    }

    /// The "Connect Garmin" card: for someone who said they use a Garmin and has not connected it, or when no source
    /// has given anything yet. Settings → Garmin is always there too.
    public var showsConnectGarmin: Bool {
        garmin != nil && !isGarminConnected && !isLoading && (wearsGarmin || !showsMetrics)
    }

    // Every number says what kind it is (evidence review 2026-11, §5): measured by the devices, estimated by them, or
    // computed by Overreach. Sleep stages, Garmin's scores and VO2max are the watch's estimates and never feed a rule.

    /// "Deep 1.2 h · REM 1.6 h (watch estimate)": consumer sleep staging agrees only fairly to moderately with a
    /// sleep lab (`wearable-sleep-stages`).
    public var sleepCaption: String? {
        guard let metrics, metrics.deepSleepSeconds != nil || metrics.remSleepSeconds != nil else { return nil }
        let hours = { (seconds: Double?) in self.format.number((seconds ?? 0) / 3_600, maxFractionDigits: 1) }
        return L10n.format(
            "Deep {1} h · REM {2} h (watch estimate)", hours(metrics.deepSleepSeconds), hours(metrics.remSleepSeconds)
        )
    }

    /// "RMSSD · 7-day avg 42 ms": the statistic shown for the latest night, and its weekly average. RMSSD and SDNN are
    /// separate series and never averaged together (ADR-0025).
    public var hrvCaption: String? {
        let latest = ([metrics].compactMap { $0 } + week.reversed()).lazy.compactMap(\.hrvMetric).first
        guard let latest else { return nil }
        let statistic = latest.rawValue.uppercased()
        guard let weekly = average({ $0.hrv(latest) }) else { return statistic }
        return statistic + " · " + self.weekly(format.number(weekly, maxFractionDigits: 0) + " ms")
    }

    /// Body Battery and stress are Garmin's own scores, not validated independently (`composite-scores`).
    public var bodyBatteryCaption: String { L10n.text("Garmin's estimate") }
    public var stressCaption: String { L10n.text("Garmin's estimate") }
    /// Watch VO2max estimates have a wide individual error: useful as a long-term trend (`wearable-vo2max`).
    public var vo2MaxCaption: String { L10n.text("Watch estimate, follow the trend") }
    public var restingHeartRateCaption: String? {
        average(\.restingHeartRate).map { weekly(format.number($0, maxFractionDigits: 0) + " bpm") }
    }
    public var sleepAverageCaption: String? {
        average(\.sleepSeconds).map { weekly(format.number($0 / 3_600, maxFractionDigits: 1) + " h") }
    }
    /// "Usually 8,400 a day" once there are enough days for the usual day (`walking-load-baseline`), otherwise the
    /// weekly average.
    public var stepsCaption: String? {
        if let usualSteps {
            return L10n.format("Usually {1} a day", format.number(usualSteps, maxFractionDigits: 0))
        }
        return average { $0.steps.map(Double.init) }.map { weekly(format.number($0, maxFractionDigits: 0)) }
    }

    /// "From Apple Health · Garmin" — where today's numbers come from.
    public var sourcesText: String? {
        guard let metrics, !metrics.sources.isEmpty else { return nil }
        let names = DataSourceKind.allCases.filter(metrics.sources.contains).map(\.displayName)
        return L10n.format("From {1}", names.joined(separator: " · "))
    }

    private var sourceWarningSignature: String? {
        guard !failedSources.isEmpty else { return nil }
        return failedSources.map { kind in "\(kind.rawValue):\(failureReasons[kind] ?? "")" }.joined(separator: "\n")
    }
    public var showsSourceWarning: Bool {
        guard let sourceWarningSignature else { return false }
        return dismissedSourceWarningSignature != sourceWarningSignature
    }
    public var sourceWarningMessage: String {
        let missingEntitlement =
            sourceWarningDetail?.localizedCaseInsensitiveContains("com.apple.developer.healthkit") == true
        if failedSources.contains(.appleHealth), missingEntitlement {
            return L10n.text("Apple Health is not connected on this install. Open Settings to connect it.")
        }
        let names = failedSources.map(\.displayName).joined(separator: ", ")
        return L10n.format("{1} could not be updated. Open Settings to check its connection.", names)
    }
    public func dismissSourceWarning() {
        guard let sourceWarningSignature else { return }
        dismissedSourceWarningSignature = sourceWarningSignature
        saveDismissedSourceWarningSignature(sourceWarningSignature)
    }
    /// "Apple Health: <system message>" for each failed source, one per line.
    public var sourceWarningDetail: String? {
        let lines = failedSources.compactMap { kind in failureReasons[kind].map { "\(kind.displayName): \($0)" } }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }
    public var showsNoDataHint: Bool { !isLoading && metrics == nil && failedSources.isEmpty }
    /// The "Connect Apple Health" button: shown while there is nothing to display.
    public var showsConnectHealth: Bool { !isLoading && metrics == nil }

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
        resetForLoad()
        defer {
            if activeLoad == loadID {
                isLoading = false
                activeLoad = nil
            }
        }

        let calendar = calendar
        let today = CalendarDay(now, calendar: calendar)
        if optionalStrengthDay != today { optionalStrengthDay = nil }
        let storedProfile = try? await profiles?.profile()
        async let garminConnection = garmin?.connection()
        let snapshot = await recordLoader.load(
            now: now, profile: storedProfile, settings: readinessSettings, calendar: calendar
        )
        guard activeLoad == loadID else { return }
        let profile: AthleteProfile?
        var linkSuggestions: [RunLinkSuggestion] = []
        if let storedProfile, let profiles, !snapshot.runOriginals.isEmpty {
            let runs = RunDeduplication.resolve(snapshot.runOriginals, choices: activityMatchChoices().runs)
                .runs.map(\.activity)
            profile = await RunCompletionSync.reconcile(
                storedProfile, runs: runs, repository: profiles, now: now, calendar: calendar
            )
            if let goal = profile?.goal, goal.kind == .hybrid {
                let candidates = runs.map { $0.applying(profile?.timeTrialRuns ?? []) }
                linkSuggestions = NearbyRunMatching.find(
                    schedule: goal.scheduledRuns, runs: candidates, now: now, calendar: calendar
                ).suggested.map { RunLinkSuggestion($0, calendar: calendar) }
            }
        } else {
            profile = storedProfile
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
        loggedSessionCount = snapshot.record.sessions.count + snapshot.strengthOriginals.count
        loggedRunCount = snapshot.runOriginals.count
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
        readiness = assessment.readiness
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

    private func easyRunEffortText(_ comparison: EasyRunEffortComparison.Result) -> String {
        L10n.format(
            "On confirmed easy runs, recent effort was {1}/10 ({2} runs, {3}–{4}) versus {5}/10 "
                + "({6} earlier runs, {7}–{8}). You confirmed similar conditions. Review route and weather.",
            format.number(comparison.recentMedian, maxFractionDigits: 1),
            String(comparison.recent.count), date(comparison.recentDateRange.lowerBound),
            date(comparison.recentDateRange.upperBound),
            format.number(comparison.referenceMedian, maxFractionDigits: 1), String(comparison.reference.count),
            date(comparison.referenceDateRange.lowerBound), date(comparison.referenceDateRange.upperBound)
        )
    }

    private func date(_ day: CalendarDay) -> String {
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
        rotationSummary = nil
        scheduledRunsToday = []
        weekProgress = nil
        weekReplanReason = nil
        strengthTargetMet = false
        calendarWeekStrengthTargetMet = false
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
        let blockStrengthUnavailable = loadBlockStrength(
            strengthAnswers.block, schedule: goal?.scheduledStrength ?? [], today: today
        )
        let assignedRoutine = assignment?.routineID.flatMap { id in record.routines.first { $0.id == id } }
        loadWorkoutContext(today: today, profile: profile, record: record,
                           plannedRoutine: assignedRoutine ?? pendingBlockStrength?.routine, now: now,
                           sessionsAvailable: !snapshot.sessionsFailed)
        updateDeloadSession()
        loadWeekProgress(strengthAnswers.calendar)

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
        let strength = resolved.routine ?? plannedRoutine(record: record)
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
        updateCompletedSessions(record: record, runs: activeRuns, profile: profile, now: now)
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

    private func currentRotationStrength(_ context: RotationStrengthContext) -> (RotationStrength, Bool) {
        let usesRotation = !strengthTargetMet && !context.blockStrengthUnavailable && recentWorkouts?.planned == nil
            && context.assignment == nil && !context.strengthDone
        guard usesRotation else { return (RotationStrength(), false) }
        return (
            rotationStrength(context.rotation, today: context.today, record: context.record,
                             adjustments: context.adjustments), true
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

    private func loadDeloadFollowUp(
        profile: AthleteProfile?, snapshot: TrainingRecordLoader.Snapshot, now: Date
    ) {
        guard let profile, !snapshot.sessionsFailed, !snapshot.localReadFailed,
              case let .startStrength(routine) = heroTrainingAction else { return }
        let record = snapshot.record
        let familiar = record.sessions.contains {
            $0.isCompleted(through: now) && ($0.routineID == routine.id
                || SessionRotation.slot(for: $0).name == routine.name)
        }
        deloadFollowUp = DeloadFollowThroughAssessment.assess(
            profile: profile, training: record, familiarStrengthDue: familiar, now: now, calendar: calendar
        ).map { DeloadFollowUpCard($0, format: format, calendar: calendar) }
    }

    private func loadBlockStrength(
        _ assessment: StrengthPlanningAssessment.BlockStrength, schedule: [PlannedStrength], today: CalendarDay
    ) -> Bool {
        guard !schedule.contains(where: { $0.day == today }) else { return false }
        strengthTargetMet = assessment.targetMet
        let candidate = assessment.pending
        let isBooked = candidate?.isScheduled(in: schedule, from: today) == true
        let unavailable = isBooked || candidate?.isEligible(on: today) == false
        pendingBlockStrength = unavailable ? nil : candidate
        return unavailable
    }

    private func strengthPlanningAssessment(
        goal: TrainingGoal?, profile: AthleteProfile?, currentBlock: TrainingBlock?,
        snapshot: TrainingRecordLoader.Snapshot, now: Date
    ) -> StrengthPlanningAssessment.CalendarAnswer {
        updateWeekReviewRows(goal: goal, snapshot: snapshot, now: now)
        return StrengthPlanningAssessment.calendar(
            .init(
                strength: goal?.scheduledStrength ?? [], runs: goal?.scheduledRuns ?? [],
                sessions: snapshot.allSessions, recordedRuns: snapshot.record.runs,
                restDays: profile?.restDays ?? [], deloadDays: deloadDays(from: CalendarDay(now, calendar: calendar)),
                currentBlock: currentBlock
            ), now: now, sessionsAvailable: !snapshot.sessionsFailed, calendar: calendar
        )
    }

    private func updateWeekReviewRows(
        goal: TrainingGoal?, snapshot: TrainingRecordLoader.Snapshot, now: Date
    ) {
        completedWeekSessions = completedWeekReviewRows(goal: goal, snapshot: snapshot, now: now)
        plannedWeekOccurrences = plannedWeekReviewRows(goal: goal, snapshot: snapshot, now: now)
    }

    private func completedWeekReviewRows(
        goal: TrainingGoal?, snapshot: TrainingRecordLoader.Snapshot, now: Date
    ) -> [TodayCompletedSession] {
        let weekInterval = calendar.dateInterval(of: .weekOfYear, for: now)
        let dateStyle = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
            .weekday(.abbreviated).day().month(.abbreviated)
        let completedStrength = snapshot.allSessions.filter { session in
            guard session.isCompleted(through: now), let weekInterval else { return false }
            return session.startedAt >= weekInterval.start && session.startedAt < weekInterval.end
        }.map { session in
            (session.startedAt, TodayCompletedSession(
                id: "strength:\(session.id)", title: session.name,
                date: session.startedAt.formatted(dateStyle), reference: .strength(session.id)
            ))
        }
        let linkedCompletions = (goal?.scheduledRuns ?? []).compactMap(\.completion)
        let missingRunSnapshots = linkedCompletions.filter { completion in
            !snapshot.record.runs.contains(where: completion.matches)
        }.map { completion in
            RunActivity(
                id: completion.activityID, source: completion.source, startedAt: completion.startedAt,
                durationSeconds: completion.durationSeconds, distanceMeters: completion.distanceMeters ?? 0
            )
        }
        let completedRuns = (snapshot.record.runs + missingRunSnapshots).filter { run in
            guard let weekInterval, run.durationSeconds.isFinite, run.durationSeconds >= 0 else { return false }
            let end = run.startedAt.addingTimeInterval(run.durationSeconds)
            return run.startedAt >= weekInterval.start && run.startedAt < weekInterval.end && end <= now
        }.map { run in
            (run.startedAt, TodayCompletedSession(
                id: "run:\(run.source.rawValue):\(run.id)", title: run.name ?? L10n.text("Run"),
                date: run.startedAt.formatted(dateStyle), reference: .run(run)
            ))
        }
        return (completedStrength + completedRuns).sorted { $0.0 > $1.0 }.map(\.1)
    }

    private func plannedWeekReviewRows(
        goal: TrainingGoal?, snapshot: TrainingRecordLoader.Snapshot, now: Date
    ) -> [TodayPlannedOccurrence] {
        let weekInterval = calendar.dateInterval(of: .weekOfYear, for: now)
        let dateStyle = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)
            .weekday(.abbreviated).day().month(.abbreviated)
        let strengthSchedule = goal?.scheduledStrength ?? []
        let exerciseNames = Exercise.displayNames(snapshot.record.exercises)
        let strengthOccurrences: [(CalendarDay, TodayPlannedOccurrence)] = strengthSchedule.compactMap { entry in
            guard let weekInterval, entry.day.startDate(in: calendar) >= weekInterval.start,
                  entry.day.startDate(in: calendar) < weekInterval.end, let routineID = entry.routineID else {
                return nil
            }
            let completed = snapshot.allSessions.first { session in
                session.routineID == routineID && CalendarDay(session.startedAt, calendar: calendar) == entry.day
                    && session.isCompleted(through: now)
            }
            let routine = snapshot.record.routines.first { $0.id == routineID }
            let title = entry.displayName(routineName: routine?.name)
            let names = routine?.exerciseIDs.compactMap { exerciseNames[$0] } ?? []
            let detail = names.isEmpty ? nil : L10n.format("Exercises: {1}", names.joined(separator: " · "))
            return (entry.day, TodayPlannedOccurrence(
                id: entry.id, title: title, date: entry.day.startDate(in: calendar).formatted(dateStyle),
                status: completed == nil ? nil : L10n.text("Completed"), detail: detail, reference: .strength(entry)
            ))
        }
        let runOccurrences: [(CalendarDay, TodayPlannedOccurrence)] = (goal?.scheduledRuns ?? []).compactMap { entry in
            guard let weekInterval, entry.day.startDate(in: calendar) >= weekInterval.start,
                  entry.day.startDate(in: calendar) < weekInterval.end, entry.purpose != .rest,
                  !entry.isPostponed else { return nil }
            let title = entry.calendarTitle(format: format)
            return (entry.day, TodayPlannedOccurrence(
                id: entry.id, title: title, date: entry.day.startDate(in: calendar).formatted(dateStyle),
                status: entry.completion == nil ? nil : L10n.text("Completed"), reference: .run(entry)
            ))
        }
        return (strengthOccurrences + runOccurrences).sorted { $0.0 < $1.0 }.map(\.1)
    }

    private func strengthPlanningAnswers(
        goal: TrainingGoal?, profile: AthleteProfile?, currentBlock: TrainingBlock?,
        snapshot: TrainingRecordLoader.Snapshot, now: Date
    ) -> (calendar: StrengthPlanningAssessment.CalendarAnswer, block: StrengthPlanningAssessment.BlockStrength) {
        let calendarAnswer = strengthPlanningAssessment(
            goal: goal, profile: profile, currentBlock: currentBlock, snapshot: snapshot, now: now
        )
        let blockAnswer = StrengthPlanningAssessment.block(
            in: currentBlock, routines: snapshot.record.routines, targetSessions: snapshot.allSessions,
            rotationSessions: snapshot.record.sessions, now: now,
            sessionsAvailable: !snapshot.sessionsFailed, calendar: calendar
        )
        return (calendarAnswer, blockAnswer)
    }

    private func loadWeekProgress(_ assessment: StrengthPlanningAssessment.CalendarAnswer) {
        weekProgress = assessment.progress
        calendarWeekStrengthTargetMet = assessment.strength.targetMet == true
    }

    private func updateCompletedSessions(
        record: TrainingRecord, runs: [PlannedRun], profile: AthleteProfile?, now: Date
    ) {
        completedSessions = heroTrainingAction == .trainedToday ? TodayDone.completedSessions(
            record, plannedRuns: runs, effortScale: profile?.effortScale ?? .rpe,
            today: calendar.startOfDay(for: now)...now, format: format
        ) : []
    }

    /// Records today as a deliberate rest. The hero then shows a calm confirmation (ADR-0041, rule 7).
    public func logRest(now: Date = .now) async {
        await setRest(true, now: now)
    }

    public func undoRest(now: Date = .now) async {
        await setRest(false, now: now)
    }

    private func setRest(_ rest: Bool, now: Date) async {
        guard let profiles, var profile = try? await profiles.profile() else { return }
        let today = CalendarDay(now, calendar: calendar)
        if rest { profile.logRest(on: today) } else { profile.undoRest(on: today) }
        guard (try? await profiles.save(profile)) != nil else { return }
        restLoggedToday = rest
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
        if let strength, !strengthRest { return .startStrength(strength) }
        if let runAction, hasScheduledRun || (!strengthRest && !strengthTargetMet) { return runAction }
        if strengthTargetMet || strengthRest || runs.contains(where: { $0.purpose == .rest }) { return .rest }
        return .train
    }

    private struct RotationStrength {
        var routine: Routine?
        var swapped = false
        var postponed = false
    }

    private func pendingRotation(after resolved: RotationStrength) -> String? {
        guard resolved.routine == nil, !resolved.postponed, let pending = recentWorkouts?.rotation?.next else {
            return nil
        }
        return L10n.format("Next in your rotation: {1}", pending.name)
    }

    private func rotationStrength(
        _ projection: RotationProjection?, today: CalendarDay, record: TrainingRecord,
        adjustments: [RotationAdjustment]
    ) -> RotationStrength {
        guard let projection else { return RotationStrength() }
        let originalDay = projection.last.day.adding(days: projection.cadenceDays, calendar: calendar)
        if originalDay == today, projection.upcoming.first?.day != today { return RotationStrength(postponed: true) }
        guard let projected = projection.session(on: today) else { return RotationStrength() }
        let target = adjustments.last { adjustment in
            guard adjustment.day == today, case let .swap(from, _) = adjustment.kind else { return false }
            return from == projected.slot.id
        }
        let slotID: String
        if case let .swap(_, swapped)? = target?.kind { slotID = swapped } else { slotID = projected.slot.id }
        let routine = Self.rotationRoutine(slotID, record: record)
        if slotID.hasPrefix("name:") { nameBasedRotationRoutine = routine?.id }
        return RotationStrength(routine: routine, swapped: target != nil)
    }

    private static func rotationRoutine(_ slotID: String, record: TrainingRecord) -> Routine? {
        if let routine = record.routines.first(where: { $0.id.uuidString == slotID }) { return routine }
        guard let session = record.sessions.last(where: { SessionRotation.slot(for: $0).id == slotID })
        else { return nil }
        return Routine(id: session.routineID ?? session.id, name: session.name, focus: session.focus,
                       exerciseIDs: session.entries.map(\.exerciseID))
    }

    private func liftRun(
        _ runs: [RunActivity], record: TrainingRecord, profile: AthleteProfile?, since: Date? = nil, now: Date
    ) -> LiftRunContext? {
        let earliest = since ?? record.sessions.filter { $0.isCompleted(through: now) }.map(\.startedAt).max()
        guard let run = runs.filter({ activity in
            let end = activity.startedAt.addingTimeInterval(activity.durationSeconds)
            return activity.durationSeconds.isFinite && activity.durationSeconds > 0 && end <= now
                && end.timeIntervalSince(now) >= -RunCarryover.recentWindow
                && (earliest.map { activity.startedAt >= $0 } ?? true)
        }).max(by: { $0.startedAt < $1.startedAt }) else { return nil }
        let previous = RotationProjection.previousLegSession(
            before: run.startedAt, sessions: record.sessions, exercises: record.exercises, calendar: calendar
        )
        let goal = profile?.goal.flatMap { $0.kind == .hybrid ? $0 : nil }
        let tag = goal?.scheduledRuns.first { $0.completion?.matches(run) == true }?.purpose
        let carryover = RunCarryover.assessment(
            run: run, recentRuns: runs, checkIn: checkIn, nextSessionStart: now,
            painReport: painReports(of: goal).last { $0.matches(run) }, tag: tag
        )
        return LiftRunContext(run: run, carryover: carryover, previousLegs: previous, now: now)
    }

    private func loadRotationDecision(
        _ rotation: RotationProjection, runs: [RunActivity], record: TrainingRecord,
        profile: AthleteProfile?, now: Date
    ) {
        let today = CalendarDay(now, calendar: calendar)
        guard case .startStrength = heroTrainingAction,
              let next = rotation.upcoming.first, next.day == today, next.demand != .none,
              let context = liftRun(
                  runs, record: record, profile: profile, since: rotation.last.day.startDate(in: calendar), now: now
              ) else { return }
        legResponseRelevant = context.carryover.level != .unknown
        let legResponse = checkIn?.legResponse
        let run = context.run
        let previous = context.previousLegs
        let carryover = context.carryover
        let unavailableDays = postponementUnavailableDays(profile: profile)
        guard let suggestion = RotationAdjustment.suggest(
            projection: rotation, carryover: carryover.level, readiness: readiness.level,
            previousLegSession: previous, runDay: CalendarDay(run.startedAt, calendar: calendar),
            recorded: profile?.rotationAdjustments ?? [], legResponse: legResponse,
            postponementUnavailableDays: unavailableDays, calendar: calendar
        ) else { return }

        var partner: RotationProjection.Session?
        if case let .swap(_, lighter) = suggestion.action {
            partner = rotation.upcoming.dropFirst().first { $0.slot.id == lighter.id }
            rotationSwapRoutine = Self.rotationRoutine(lighter.id, record: record)
            guard rotationSwapRoutine != nil, profiles != nil else { return }
        }
        if case .postpone = suggestion.action, profiles == nil { return }
        rotationDecision = TodayRotationDecision(
            suggestion: suggestion, carryover: carryover, next: next, partner: partner, upcoming: rotation.upcoming,
            run: run, legResponse: legResponse,
            previousLegs: previous, readiness: readiness.level, now: now, calendar: calendar, format: format
        )
    }

    private func postponementUnavailableDays(profile: AthleteProfile?) -> Set<CalendarDay> {
        guard let profile else { return [] }
        let protectedRuns = (profile.goal?.scheduledRuns ?? []).filter {
            !$0.isPostponed && $0.purpose != .easy
        }
        return Set(profile.restDays)
            .union(profile.goal?.scheduledStrength.map(\.day) ?? [])
            .union(protectedRuns.map(\.day))
    }

    // swiftlint:disable:next function_parameter_count
    private func loadRunningPlan(
        goal: TrainingGoal?, effortReports: [RunEffortReport], today: CalendarDay, now: Date, runs: [RunActivity],
        runningBreak: DetectedDeload?, runReadFailed: Bool, lowerBody: LowerBodyLoad.Level,
        rotation: RotationProjection?, blocks: [TrainingBlock]
    ) {
        runEffortPrompt = !runReadFailed && profiles != nil
            ? RunEffortPrompt.next(runs: runs, reports: effortReports, now: now, calendar: calendar,
                                   format: format) : nil
        let running = goal?.running
        let schedule = goal?.scheduledRuns.filter { !$0.isPostponed } ?? []
        let yesterday = today.adding(days: -1, calendar: calendar).startDate(in: calendar)
        let latestRun = schedule.compactMap(\.completion).filter {
            $0.durationSeconds.isFinite && $0.durationSeconds > 0
                && (yesterday...now).contains($0.startedAt.addingTimeInterval($0.durationSeconds))
        }.max { $0.startedAt < $1.startedAt }
        recentRunPain = latestRun?.painDuring == true || latestRun?.painAfter == true
        runWindows = rotation?.runWindows(from: today, calendar: calendar) ?? []
        scheduledRunsToday = schedule.filter { $0.day == today }
            .map { ScheduledTrainingRow.run($0, format: format, calendar: calendar) }
        runPainPrompt = running?.aimsForPainFree == true && !runReadFailed
            ? RunPainPrompt.next(runs: runs, reports: painReports(of: goal), now: now, calendar: calendar,
                                 format: format) : nil
        guard keptPlannedRunDay != today, symptomAdvice == nil else { return }
        if let decision = EasyRunAdvisor.advise(
            goal: running, targetDay: goal?.targetDate, schedule: schedule, readiness: readiness, metrics: metrics,
            runs: runReadFailed ? [] : runs, now: now, calendar: calendar,
            runningBreak: runReadFailed ? nil : runningBreak, strength: goal?.scheduledStrength ?? [],
            priority: goal?.effectivePriority ?? .balanced, allowEffortOnly: !runReadFailed,
            lowerBody: lowerBody, rotation: rotation,
            legSpacedRuns: blocks.reduce(into: Set<UUID>()) { $0.formUnion($1.legSpacedRunIDs) }
        ), decision != .plannedRest {
            let progression = running?.aimsForPainFree == true && !runReadFailed
                ? RunWalkProgression.advise(
                    goal: running, runs: runs, outcomes: schedule.compactMap(\.completion),
                    painReports: goal?.runPainReports ?? [], now: now, calendar: calendar
                ) : nil
            runProgression = progression
            runningOption = RunningOption(
                goal: goal, decision: decision, hasRunToday: !scheduledRunsToday.isEmpty,
                lowerBody: lowerBody, progression: progression, calendar: calendar, format: format, rotation: rotation
            )
        }
    }

    /// Every answer known for the goal's runs: those stored with planned entries and those stored by run.
    private func painReports(of goal: TrainingGoal?) -> [RunPainReport] {
        (goal?.scheduledRuns.compactMap { $0.completion?.painReport } ?? []) + (goal?.runPainReports ?? [])
    }

    /// Saves the answers for a run Today asked about. A run linked to a planned entry keeps them there; any other
    /// run stores them by run. Severities are 0–10; `settledByMorning` applies only when there was pain.
    @discardableResult
    public func saveRunPain(
        _ prompt: RunPainPrompt, during: Int?, after: Int?, settledByMorning: Bool?, now: Date = .now
    ) async -> Bool {
        guard let profiles, var profile = try? await profiles.profile(), var goal = profile.goal else { return false }
        var report = prompt.report
        switch prompt.question {
        case .severity: report.answer(during: during, after: after, settledByMorning: settledByMorning)
        case .settled:
            report.answer(during: report.severityDuring, after: report.severityAfter,
                          settledByMorning: settledByMorning)
        }
        var schedule = goal.scheduledRuns
        if let index = schedule.firstIndex(where: { $0.completion?.matches(report.asActivity) == true }),
           var completion = schedule[index].completion {
            completion.painDuring = report.painDuring
            completion.painAfter = report.painAfter
            completion.severityDuring = report.severityDuring
            completion.severityAfter = report.severityAfter
            completion.settledByMorning = report.settledByMorning
            schedule[index] = schedule[index].updatingCompletion(completion)
            goal.setRunningSchedule(schedule)
        } else {
            goal.record(report)
        }
        profile.goal = goal
        guard (try? await profiles.save(profile)) != nil else { return false }
        await load(now: now)
        return true
    }

    public func confirmRunLink(_ suggestion: RunLinkSuggestion, now: Date = .now) async -> Bool {
        guard let profiles, runLinkSuggestions.contains(where: { $0.id == suggestion.id }),
              await RunCompletionSync.confirm(suggestion.candidate, repository: profiles, calendar: calendar) else {
            return false
        }
        await load(now: now)
        return true
    }

    /// A nil answer explicitly skips this run; it keeps the heart-rate estimate rather than storing zero effort.
    @discardableResult
    public func saveRunEffort(
        _ prompt: RunEffortPrompt, rpe: Double?, easyRunProtocol: String? = nil,
        conditionsComparable: Bool = false, progressionComparable: Bool = false, now: Date = .now
    ) async -> Bool {
        if let rpe, !rpe.isFinite || !(0...10).contains(rpe) { return false }
        guard let profiles, var profile = try? await profiles.profile() else { return false }
        profile.record(RunEffortReport(
            prompt.report.asActivity, sessionRPE: rpe, skipped: rpe == nil ? true : nil,
            easyRunProtocol: rpe == nil ? nil : easyRunProtocol,
            conditionsComparable: rpe == nil ? nil : conditionsComparable,
            progressionComparable: rpe == nil ? nil : progressionComparable
        ))
        guard (try? await profiles.save(profile)) != nil else { return false }
        await load(now: now)
        return true
    }

    /// Replaces today's planned run with the easy run Today proposed. The entry keeps its identity and dates.
    public func applyRunningAdjustment(now: Date = .now) async {
        guard let adjustment = runningOption?.adjustment, let profiles,
              var profile = try? await profiles.profile(), var goal = profile.goal else { return }
        var schedule = goal.scheduledRuns
        let today = CalendarDay(now, calendar: calendar)
        let tomorrow = today.adding(days: 1, calendar: calendar)
        guard adjustment.original.day == today, let index = schedule.firstIndex(of: adjustment.original),
              goal.targetDate.map({ !(today...tomorrow).contains($0) }) ?? true,
              !schedule.contains(where: { other in
                  other.id != adjustment.runID && !other.isPostponed
                      && (other.day == today || (other.day == tomorrow && other.purpose == .race))
              }) else { return }
        let updated = adjustment.original.easingTo(minutes: adjustment.minutes)
        schedule[index] = updated
        goal.setRunningSchedule(schedule)
        profile.goal = goal
        guard (try? await profiles.save(profile)) != nil else { return }
        await load(now: now)
    }

    /// Keeps the planned run as scheduled and stops proposing a change for the rest of today. Nothing is saved.
    public func keepPlannedRun(now: Date = .now) {
        keptPlannedRunDay = CalendarDay(now, calendar: calendar)
        runningOption = nil
        if case .runEasy = heroTrainingAction { heroTrainingAction = .reviewRun }
    }

    // MARK: Deload

    /// Accepts the proposed deload: a deload week from today. It also resets "weeks since the last deload".
    public func acceptDeload(now: Date = .now) async {
        guard let profiles, var profile = try? await profiles.profile() else { return }
        let today = CalendarDay(now, calendar: calendar)
        let plan = deloadPlan
        profile.deloads.append(DeloadRecord(
            start: today, days: plan.durationDays, forLifeStress: plan == .stressAware ? true : nil,
            followUp: DeloadFollowUp(acceptedOn: today)
        ))
        profile.deloadPostponedUntil = nil
        try? await profiles.save(profile)
        await load(now: now)
    }

    /// Persists an answer or skip before hiding the question. Save failure leaves it available for retry.
    @discardableResult
    public func answerDeloadFollowUp(
        _ card: DeloadFollowUpCard, answer: DeloadFollowUp.Answer, now: Date = .now
    ) async -> Bool {
        guard let profiles else { return false }
        let day = CalendarDay(now, calendar: calendar)
        do {
            try await profiles.updateProfile { profile in
                guard let index = profile.deloads.firstIndex(where: { $0.start == card.start }),
                      var followUp = profile.deloads[index].followUp else { throw CancellationError() }
                followUp.record(answer, on: day)
                profile.deloads[index].followUp = followUp
            }
        } catch { return false }
        await load(now: now)
        dismissPendingPrompt()
        return true
    }

    /// Hides the proposal for a week. It comes back then if training and recovery still suggest it.
    public func postponeDeload(now: Date = .now) async {
        guard let profiles, var profile = try? await profiles.profile() else { return }
        profile.deloadPostponedUntil = CalendarDay(now, calendar: calendar).adding(days: 6, calendar: calendar)
        try? await profiles.save(profile)
        deloadAdvice = nil
    }

    /// Answers whether a detected break counted as a deload, as Plan does (ADR-0029). A yes resets the deload
    /// interval; a no lets the proposal through.
    public func reviewBreak(accepted: Bool, now: Date = .now) async {
        guard let profiles, case let .confirmBreak(period) = deloadAdvice?.state,
              var profile = try? await profiles.profile() else { return }
        profile.recordDeloadDecision(DeloadDecision(
            start: period.start, end: period.end, reason: period.reason, accepted: accepted,
            discipline: period.discipline
        ))
        try? await profiles.save(profile)
        await load(now: now)
    }

    private func loadStrengthOption(
        today: CalendarDay, now: Date, assignedRoutine: Routine?,
        snapshot: TrainingRecordLoader.Snapshot
    ) {
        let record = snapshot.record
        let historyStart = now.addingTimeInterval(-ProgressionTargets.historyWindow)
        let familiarityStart = today.adding(days: -EasyStrengthAdjustment.familiarityDays, calendar: calendar)
            .startDate(in: calendar)
        strengthInputs = StrengthInputs(
            assignedRoutine: assignedRoutine,
            plannedRoutine: snapshot.settingsFailed ? nil : pendingBlockStrength?.routine,
            sessions: record.sessions,
            catalog: assignedRoutine != nil && snapshot.settingsFailed ? [] : record.exercises,
            settings: record.settings, historyStart: historyStart, familiarityStart: familiarityStart
        )
        rebuildStrengthOption()
    }

    // MARK: Next strength session

    /// Only a dated strength session gets a comparison without asking.
    public var canRequestStrengthOption: Bool {
        strengthInputs != nil && strengthInputs?.assignedRoutine == nil && !restLoggedToday
    }

    public var showsOptionalStrength: Bool {
        canRequestStrengthOption && optionalStrengthDay != nil && optionalStrengthDay == loadedDay
    }

    public func setShowsOptionalStrength(_ show: Bool) {
        guard canRequestStrengthOption else { return }
        optionalStrengthDay = show ? loadedDay : nil
        rebuildStrengthOption()
    }

    /// Says which workout the athlete will do next, when the app could not tell or guessed wrong. It lasts for today.
    public func chooseStrengthSession(_ id: String) {
        guard let day = loadedDay, strengthChoices.contains(where: { $0.id == id }) else { return }
        chosenWorkout = (day, id)
        updateStrengthChoices()
        rebuildStrengthOption()
        updateDeloadSession()
    }

    /// Completed sessions in this window are enough to see a rotation of up to six workouts done once or twice a week.

    private struct WorkoutContext {
        let sessions: [StrengthSession]
        let catalog: [Exercise]
        let settings: [UUID: ProgressionSettings]
        let rotation: SessionRotation?
        /// The routine a declared plan or today's assignment has next. It wins over a detected rotation.
        let planned: SessionRotation.Slot?
        let recent: [SessionRotation.Slot]
        let routine: Routine?
        let prescriptionSessions: [StrengthSession]
        let adjustment: TrainingBlock.WeekAdjustment?
        let effortScale: EffortScale
    }

    private struct StrengthInputs {
        let assignedRoutine: Routine?
        let plannedRoutine: Routine?
        let sessions: [StrengthSession]
        let catalog: [Exercise]
        let settings: [UUID: ProgressionSettings]
        let historyStart: Date
        let familiarityStart: Date
    }

    private struct RotationStrengthContext {
        let rotation: RotationProjection?
        let today: CalendarDay
        let record: TrainingRecord
        let adjustments: [RotationAdjustment]
        let assignment: PlannedStrength?
        let blockStrengthUnavailable: Bool
        let strengthDone: Bool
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

    /// The workout that comes next: the athlete's choice for today, the plan's next routine, or the rotation's next.
    private var nextWorkout: StrengthOption.Basis? {
        guard let context = recentWorkouts, context.planned == nil else { return nil }
        if let chosen = chosenWorkout, let slot = strengthChoices.first(where: { $0.id == chosen.id }) {
            return .chosen(SessionRotation.Slot(id: slot.id, name: slot.title))
        }
        return context.rotation.map { .rotation($0.next) }
    }

    private func updateStrengthChoices() {
        guard !strengthTargetMet, symptomAdvice == nil, let context = recentWorkouts, context.planned == nil else {
            strengthChoices = []
            strengthChoiceNote = nil
            return
        }
        let slots = context.rotation?.order ?? context.recent
        strengthChoices = slots.count >= 2 ? slots.map { StrengthChoice(id: $0.id, title: $0.name) } : []
        let selected = chosenWorkout?.id ?? context.rotation?.next.id
        strengthChoices = strengthChoices.map {
            StrengthChoice(id: $0.id, title: $0.title, isSelected: $0.id == selected)
        }
        if let rotation = context.rotation, rotation.order.count >= 2 {
            let cycle = rotation.order.map(\.name).joined(separator: " → ")
            strengthChoiceNote = L10n.format("You rotate through {1}. Next up: {2}.", cycle, rotation.next.name)
        } else if strengthChoices.count >= 2 {
            strengthChoiceNote = L10n.text(
                "Your recent sessions don't follow a fixed order yet. Choose the one you plan to do."
            )
        } else {
            strengthChoiceNote = nil
        }
    }

    public var showsScheduledStrengthExample: Bool {
        scheduledStrengthToday != nil && strengthOption != nil && readiness.level == .amber
    }

    public var optionalStrengthRunAdvice: [String] {
        showsOptionalStrength ? strengthRunAdvice : []
    }

    private var strengthRunAdvice: [String] {
        guard !isLoading, !restLoggedToday, symptomAdvice == nil,
              strengthInputs?.assignedRoutine != nil || showsOptionalStrength,
              let context = liftRunContext, let next = liftRunSession(at: context.now) else { return [] }
        guard let suggestion = RotationAdjustment.suggest(
            projection: nil, session: next, carryover: context.carryover.level, readiness: readiness.level,
            previousLegSession: context.previousLegs, runDay: CalendarDay(context.run.startedAt, calendar: calendar),
            legResponse: checkIn?.legResponse, calendar: calendar
        ) else { return [] }
        return TodayRotationDecision(
            suggestion: suggestion, carryover: context.carryover, next: next, partner: nil, upcoming: [],
            run: context.run, legResponse: checkIn?.legResponse, previousLegs: context.previousLegs,
            readiness: readiness.level, now: context.now, calendar: calendar, format: format
        ).explanation
    }

    private func liftRunSession(at now: Date) -> RotationProjection.Session? {
        guard let day = loadedDay, let inputs = strengthInputs else { return nil }
        let routine = inputs.assignedRoutine ?? inputs.plannedRoutine
        let slot = routine.map { SessionRotation.Slot(id: $0.id.uuidString, name: $0.name) } ?? nextWorkout?.slot
        guard let slot, let last = inputs.sessions.filter({
            SessionRotation.slot(for: $0).id == slot.id && $0.isCompleted(through: now)
        }).max(by: { $0.startedAt < $1.startedAt }) else { return nil }
        return RotationProjection.Session(
            day: day, slot: slot, demand: RotationProjection.demand(of: last, exercises: inputs.catalog)
        )
    }

    private func rebuildStrengthOption() {
        guard let inputs = strengthInputs, inputs.assignedRoutine != nil || showsOptionalStrength else {
            strengthOption = nil
            return
        }
        let routine = inputs.assignedRoutine ?? inputs.plannedRoutine
        if let routine, let option = plannedVariantOption(routine, inputs: inputs) {
            strengthOption = option
            return
        }
        strengthOption = StrengthOption.make(
            routine: routine, isDated: inputs.assignedRoutine != nil, sessions: inputs.sessions,
            exercises: inputs.catalog, settings: inputs.settings, historyStart: inputs.historyStart,
            familiarityStart: inputs.familiarityStart, format: format, basis: routine == nil ? nextWorkout : nil,
            maintenance: questionProfile?.strengthMaintenance, day: loadedDay
        )
    }

    private func plannedVariantOption(_ routine: Routine, inputs: StrengthInputs) -> StrengthOption? {
        guard let context = recentWorkouts,
              let variant = AdaptedRoutineTargets.variant(in: context.adjustment, routineID: routine.id),
              let preview = DeloadSessionPreview.make(.init(
                heading: routine.name, routine: routine, sessions: context.prescriptionSessions,
                exercises: inputs.catalog, settings: inputs.settings,
                context: .init(routine: routine, focus: routine.focus, dose: .variant(variant),
                               maximumRPE: rotationRPECap(for: routine), weightUnit: format.weightUnit),
                format: format, effortScale: context.effortScale,
                maintenance: questionProfile?.strengthMaintenance, day: loadedDay
              )) else { return nil }
        return StrengthOption(
            heading: L10n.format("Up next in your plan · {1}", routine.name),
            exerciseRows: preview.rows.map {
                .init(id: $0.id, title: $0.title, reference: $0.reference, suggestion: $0.deload)
            },
            guidance: preview.reason ?? "", evidence: ProgressionEvidence.deloadDesign.level.displayName
        )
    }

    /// The deload applied to the session that comes next. Without one, Today explains it in general terms.
    /// The plan the advice shows: the steadier week when the athlete reported stress.
    private var deloadPlan: DeloadPlan {
        switch deloadAdvice?.state {
        case let .proposed(explanation): explanation.lifeStress == .reported ? .stressAware : .standard
        case let .inProgress(_, forLifeStress): forLifeStress ? .stressAware : .standard
        default: .standard
        }
    }

    private func updateDeloadSession() {
        deloadSession = nil
        guard !strengthTargetMet, symptomAdvice == nil, let advice = deloadAdvice,
              let context = recentWorkouts else { return }
        if case .confirmBreak = advice.state { return }
        let target: (slot: SessionRotation.Slot, heading: String)
        if let planned = context.planned {
            target = (planned, L10n.format("Next in your plan: {1}", planned.name))
        } else if let basis = nextWorkout {
            switch basis {
            case let .rotation(slot): target = (slot, L10n.format("Next in your rotation: {1}", slot.name))
            case let .chosen(slot): target = (slot, L10n.format("Your choice: {1}", slot.name))
            }
        } else {
            return
        }
        let last = context.sessions.filter { SessionRotation.slot(for: $0).id == target.slot.id }
            .max { $0.startedAt < $1.startedAt }
        guard let routine = context.routine ?? last.map(Routine.init(from:)) else { return }
        let variant = AdaptedRoutineTargets.variant(in: context.adjustment, routineID: routine.id)
        let dose: RoutineSessionDose = variant.map { .variant($0) }
            ?? .reactiveDeload(stressAware: deloadPlan == .stressAware)
        deloadSession = DeloadSessionPreview.make(.init(
            heading: target.heading, routine: routine, sessions: context.prescriptionSessions,
            exercises: context.catalog, settings: context.settings,
            context: .init(routine: routine, focus: routine.focus, dose: dose,
                           maximumRPE: rotationRPECap(for: routine), weightUnit: format.weightUnit),
            format: format, effortScale: context.effortScale,
            maintenance: questionProfile?.strengthMaintenance, day: loadedDay
        ))
    }

    /// The deload card holds the next-session choice when it shows; the strength option has it otherwise.
    public var showsNextSessionInDeload: Bool { deloadHowTo != nil }

    /// How to apply the deload: to the next session shown below, or to any session when the app cannot tell which.
    public var deloadHowTo: String? {
        guard let advice = deloadAdvice else { return nil }
        if case .confirmBreak = advice.state { return nil }
        if let reason = deloadSession?.reason { return reason }
        if deloadSession != nil {
            return L10n.text("Apply it to every session of the week, starting with the next one:")
        }
        let step = ProgressionSettings.defaultIncrement(for: .barbell, weightUnit: format.weightUnit)
        let example = LoadPrescription.round(100, toIncrement: step)
        let deload = LoadPrescription.round(example * 0.9, toIncrement: step)
        return L10n.format(
            "Every session this week: for example, 4 × 6 at {1} becomes 2 × 6 at {2}, with at least 3 reps left.",
            format.weight(example), format.weight(deload)
        )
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

    private func text(for reason: ReadinessReason) -> String {
        ReadinessReasonText.text(for: reason, readiness: readiness, format: format)
    }

    /// Use activity-source steps for older walking baselines and prefer merged metric steps where available.
    private func updateMovement(
        _ snapshot: TrainingRecordLoader.Snapshot, today: CalendarDay, now: Date, profile: AthleteProfile?,
        schedule: MovementNote.Schedule
    ) {
        let activity = snapshot.record.activity
        movementWalks = snapshot.walkOriginals
        movementRoutine = profile?.walkingRoutine ?? WalkingRoutine()
        movementNow = now
        let baseline = EverydayMovement.baseline(activity, before: today, calendar: calendar)
        usualSteps = baseline.steps
        let signals = EverydayMovement.signals(activity, today: today, calendar: calendar)
        let canSuggestActivity = symptomAdvice == nil
        movementAdvice = MovementNote.notes(
            signals: signals, suggestsRecoveryWalk: canSuggestActivity && (readiness.level == .red || schedule.isRest),
            routine: movementRoutine, today: today, format: format,
            suggestActivity: canSuggestActivity, hasLegSession: schedule.hasLegSession && canSuggestActivity
        )
        if canSuggestActivity, !snapshot.sessionsFailed,
           let note = MovementNote.legSession(
               LowerBodyLoad.lastHeavy(
                   sessions: snapshot.record.sessions, exercises: snapshot.record.exercises, now: now,
                   calendar: calendar
               ),
               soreness: checkIn?.soreness,
               previousSoreness: snapshot.record.checkIns
                   .first { $0.day == today.adding(days: -1, calendar: calendar) }?.soreness,
               format: format
           ) {
            movementAdvice.append(note)
        }
    }

    /// One tap on Yes or No. The answer is kept for this walk and teaches the usual dog walk times.
    public func answerDogWalk(withDog: Bool) {
        guard let question = dogWalkQuestion else { return }
        companionAnswers.answer(question.walk, among: movementWalks, withDog: withDog)
        if pendingPrompt == .dogWalk { dismissPendingPrompt() }
    }

    public func answerDogRun(_ question: DogRunQuestion, withDog: Bool) {
        guard let current = dogRunQuestion, current.key == question.key else { return }
        let wasPending = pendingPrompt == .dogRun
        dogRunAnswers.record(withDog, for: current.key, linked: current.run.match)
        if wasPending { dismissPendingPrompt() }
    }

    private func has(_ value: (DailyMetrics) -> Double?) -> Bool {
        metrics.flatMap(value) != nil || week.contains { value($0) != nil }
    }

    private func average(_ value: (DailyMetrics) -> Double?) -> Double? {
        let values = week.compactMap(value)
        return values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
    }

    private func weekly(_ value: String) -> String {
        L10n.format("7-day avg {1}", value)
    }
}
