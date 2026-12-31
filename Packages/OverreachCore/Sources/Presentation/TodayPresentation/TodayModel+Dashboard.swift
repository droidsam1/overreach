import Analytics
import Domain
import Foundation
import PresentationKit

extension TodayModel {
    public enum WorkoutContinuation: Equatable {
        case resume(String), reviewDraft
    }

    public enum NextAction: Equatable {
        case continueWorkout(WorkoutContinuation)
        case startStrength(Routine)
        /// Cramps, headache or fatigue today: the same session by effort (`cycle-symptoms`).
        case byEffort(Routine)
        case symptomEasyRun(minutes: Int?)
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
            case .byEffort: L10n.text("Train by effort")
            case let .symptomEasyRun(minutes?): L10n.format("Run {1} min easy", String(minutes))
            case .symptomEasyRun(nil): L10n.text("Run easy")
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
        if nextAction == .train, runningOption?.withheldForFatigue == true { return L10n.text("Keep it easy today.") }
        return switch nextAction {
        case .restLogged: L10n.text("Rest logged. Recovery is training too.")
        case .checkIn where showsWeeklyStrengthCompletion && readinessLevel == .green,
             .rest where showsWeeklyStrengthCompletion:
            L10n.text("Weekly strength goal complete.")
        case .trainedToday: L10n.text("You've trained today. Recovery is part of the plan.")
        case .checkIn where shouldAskLegResponse: CheckInModel.warmupQuestion
        case let .startStrength(routine) where isHeavyLegCapped(routine),
             let .byEffort(routine) where isHeavyLegCapped(routine):
            L10n.text("Keep today's lift lighter.")
        case .startStrength where readinessLevel == .green && offeredBlockStrength != nil:
            L10n.text("Strength pending this week")
        default: runReviewTitle ?? readinessAdvice
        }
    }

    private func isHeavyLegCapped(_ routine: Routine) -> Bool {
        checkIn?.legResponse == .heavy && rotationRPECap(for: routine) != nil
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
        if let pain = painGuidance, pain.needsEmergencyCare { return withCycleReferral(pain.body) }
        if let warning = symptomUrgencyDetail { return withCycleReferral(warning) }
        if let referral = cycleReferralReason { return referral }
        if fuellingGuidance?.needsClinician == true { return HealthAdviceText.disclaimer }
        if let pain = painGuidance, symptomAdvice == pain.title { return pain.body }
        if readiness.reasons.contains(where: \.advisesSkippingTraining) {
            return readiness.reasons.first.map { text(for: $0) } ?? ""
        }
        if nextAction == .train, let option = runningOption, option.withheldForFatigue, let context = option.context {
            return context
        }
        if checkIn?.legResponse == .limited { return L10n.text("Your legs don't move as usual.") }
        if nextAction == .restLogged || nextAction == .trainedToday, !tomorrowSessions.isEmpty {
            let titles = tomorrowSessions.map { [$0.title, $0.detail].compactMap { $0 }.joined(separator: " · ") }
            return L10n.format("Tomorrow: {1}", titles.joined(separator: " · "))
        }
        if let pain = painGuidance { return pain.reason }
        if shouldAskLegResponse { return L10n.text("You ran recently and your next lift works your legs.") }
        if rotationCanBeShown, let reason = rotationDecision?.legResponseReason { return reason }
        if nextAction == .checkIn, showsWeeklyStrengthCompletion, readinessLevel == .green { return checkInButtonTitle }
        if nextAction == .rest, showsWeeklyStrengthCompletion, let pending = pendingBlockStrength {
            let row = PendingBlockStrengthRow(pending, calendar: calendar, locale: format.locale)
            return L10n.format("{1} can be done {2}.", row.title, row.dateRange)
        }
        if let symptoms = cycleSymptomReason { return symptoms }
        if let pending = offeredBlockStrength {
            let row = PendingBlockStrengthRow(pending, calendar: calendar, locale: format.locale)
            return row.hasWindow
                ? L10n.format("{1} can be done {2}.", row.title, row.dateRange)
                : L10n.format("{1} is pending for the block week {2}.", row.title, row.dateRange)
        }
        if readinessLevel != .amber, let runReviewExplanation { return runReviewExplanation }
        return readinessSummary ?? readiness.reasons.first.map { text(for: $0) }
            ?? L10n.text("No recovery signals call for reducing training today.")
    }

    /// Orders existing actions for the first viewport.
    public var nextAction: NextAction {
        let action = baseAction
        return action == .rest && restLoggedToday && fuellingGuidance?.needsClinician != true ? .restLogged : action
    }

    private var baseAction: NextAction {
        guard loadedDay != nil else { return .loading }
        if assessmentFailed { return .retry }
        if symptomAdvice != nil { return .rest }
        if showsCheckIn, suggestedContextQuestion != nil { return .checkIn }
        if readinessLevel == .red { return .rest }
        if case .proposed = deloadAdvice?.state { return .deload }
        if shouldAskLegResponse { return .checkIn }
        if isLoading, case .startStrength = heroTrainingAction { return .loading }
        if readinessLevel == .amber { return cycleAction ?? heroTrainingAction }
        if !completedSessions.isEmpty, heroTrainingAction == .reviewRun || heroTrainingAction == .trainedToday {
            return heroTrainingAction
        }
        if showsSourceWarning, readinessLevel == .unknown { return .retry }
        if showsConnectGarmin, !showsMetrics { return .connectGarmin }
        if showsConnectHealth, !showsMetrics { return .connectHealth }
        if readinessLevel == .unknown, showsCheckIn, checkIn == nil { return .checkIn }
        return readinessLevel == .green ? heroTrainingAction : .train
    }

    /// The single prompt under the hero. Fixed at each load: answering or dismissing one reveals the next on the next
    /// load, not at once.
    public var pendingPrompt: TodayPrompt? { pendingPrompt(continuing: nil) }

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
        facts.checkIn = hasSomethingToAskInCheckIn
        facts.deloadFollowUp = workout == nil && symptomAdvice == nil && readiness.level != .red
            && !restLoggedToday && deloadFollowUp != nil
        facts.connectHealth = showsConnectHealth
        facts.connectGarmin = showsConnectGarmin
        facts.periodFlow = showsTrainingGuidance && cycleToday.facts.asksFlow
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

    /// The routes from Today to level 2, in order: Why · Other options · Recovery · History. Recovery and
    /// History appear when there is data behind them; with none, there are no links.
    public enum Link: Equatable, Sendable { case why, otherOptions, recovery, history }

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
        // With symptom options the hero's own "Other options" also leads to these.
        if showsOtherOptions, !showsCycleOptions(continuing: nil) { links.append(.otherOptions) }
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
}
