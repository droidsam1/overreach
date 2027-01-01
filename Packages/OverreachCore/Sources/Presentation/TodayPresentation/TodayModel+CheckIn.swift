import Analytics
import Domain
import Foundation
import PresentationKit

extension TodayModel {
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

    public var asksContraceptionStop: Bool {
        guard let profile = questionProfile, profile.cycleTracking == .off, profile.cyclePausePending else { return false }
        return profile.contraceptionPausePending != false && !profile.isPregnantOrBreastfeeding
    }

    public var contraceptionStopRange: ClosedRange<Date> {
        let end = (loadedDay ?? CalendarDay(Date())).startDate(in: calendar)
        let start = questionProfile?.cyclePausedUntil?.startDate(in: calendar) ?? .distantPast
        return min(start, end)...end
    }

    /// Saves one answer to the profile and never asks that question again. Returns false if it could not be saved.
    @discardableResult
    public func answerProfileQuestion(_ answer: String, contraceptionStop: Date? = nil) async -> Bool {
        guard let question = profileQuestion?.question, let profiles, let today = loadedDay else { return false }
        let wasPending = pendingPrompt == .profileQuestion
        let stop = asksContraceptionStop ? contraceptionStop.map { CalendarDay($0, calendar: calendar) } : nil
        do {
            try await profiles.updateProfile { stored in
                stored.applyCyclePause(today: today)
                if let updated = question.apply(answer: answer, to: stored) { stored = updated }
                stored.applyCyclePause(today: today, contraceptionStopped: stop)
            }
            questionProfile = (try? await profiles.profile()) ?? questionProfile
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

    /// The check-in button only shows when check-ins can be stored.
    public var showsCheckIn: Bool { checkIns != nil }
    /// The check-in card holds Today's single prompt slot only while an answer is missing: today's energy, a context
    /// question, the cause of an HRV or resting HR deviation, or the warm-up leg response.
    var hasSomethingToAskInCheckIn: Bool {
        showsCheckIn && (checkIn?.energy == nil || suggestedContextQuestion != nil || shouldAskLegResponse
            || asksDeviationCause)
    }

    /// Only the cause of the deviation is left: the card asks that and opens the check-in, with no energy scale.
    public var checkInAsksOnlyDeviationCause: Bool {
        showsCheckIn && checkIn?.energy != nil && suggestedContextQuestion == nil && !shouldAskLegResponse
            && asksDeviationCause
    }

    private var asksDeviationCause: Bool {
        !isLoading && checkIn?.deviationCause == nil && ReadinessRules.asksForDeviationCause(readiness)
    }

    /// The toolbar route to the check-in, which stays once the card has left; `nil` hides it.
    public var checkInToolbarTitle: String? {
        guard showsCheckIn, loadedDay != nil else { return nil }
        return checkIn == nil ? L10n.text("How do you feel today?") : L10n.text("Edit today's check-in")
    }

    public var checkInButtonTitle: String {
        if let title = CheckInModel.title(for: suggestedContextQuestion) { return title }
        if shouldAskLegResponse { return CheckInModel.warmupQuestion }
        if checkInAsksOnlyDeviationCause { return CheckInModel.deviationQuestion }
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

    var suggestedContextQuestion: CheckIn.Context.Question? {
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

    /// The one-tap feeling scale of the check-in prompt, in the order and with the values the check-in stores.
    public var quickCheckIn: [ScaleOption] { quickCheckInOptions() }

    /// Saves the one-tap answer and reloads. When the answer changes the decision (`quickCheckInNeedsDetails`),
    /// the view opens the full check-in next.
    @discardableResult
    public func answerQuickCheckIn(
        _ answer: Int, continuing workout: WorkoutContinuation? = nil, now: Date = .now
    ) async -> Bool {
        quickCheckInNeedsDetails = QuickCheckIn.needsDetails(answer, settings: readinessSettings)
        return await saveQuickCheckIn(answer, continuing: workout, now: now)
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
}
