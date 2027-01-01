import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

/// The cycle on Today: the urgent referral, symptom options, the flow question and the week line
/// (`docs/design/cycle-implementation.md` S8, S9). Nothing here shows with tracking off.
extension TodayModel {
    /// Keep a separate reassurance about soreness out of an active symptom precaution.
    public var visiblePainGuidance: PainGuidanceCard? {
        let careUnderReferral = cycleReferralReason != nil && painGuidance?.needsCareToday == true
        guard showsTrainingGuidance || painGuidance?.needsEmergencyCare == true || careUnderReferral else {
            return nil
        }
        guard let painGuidance else { return nil }
        return painGuidance.emphasis != .calm || symptomAdvice == nil ? painGuidance : nil
    }

    var cycleReferralTitle: String? {
        cycleToday.facts.urgent.isEmpty ? nil : CycleReferralText.title
    }

    func withCycleReferral(_ text: String) -> String {
        [text, cycleReferralReason].compactMap { $0 }.joined(separator: " ")
    }

    public var cycleReferralReason: String? {
        cycleToday.facts.urgent.isEmpty
            ? nil : CycleReferralText.notes(cycleToday.facts.urgent).joined(separator: " ")
    }

    // MARK: Symptom options

    /// The options of today's session, the suggested one first. Empty unless logged symptoms turned an ordinary
    /// training day amber.
    public var cycleOptions: [CycleSessionOption] {
        guard showsTrainingGuidance, !isLoading, symptomAdvice == nil, !restLoggedToday, completedSessions.isEmpty,
              readiness.level == .amber, CycleSymptomDays.meetsThreshold(cycleToday.symptoms) else { return [] }
        if case .proposed = deloadAdvice?.state { return [] }
        return switch heroTrainingAction {
        case .startStrength: [.byEffort, .keep, .fewerSets, .rest]
        case .runEasy, .reviewRun: [.easyRun, .keep, .rest]
        default: []
        }
    }

    /// Whether the hero offers the options: not while it asks or proposes something else.
    public func showsCycleOptions(continuing workout: WorkoutContinuation?) -> Bool {
        guard !cycleOptions.isEmpty else { return false }
        return switch nextAction(continuing: workout) {
        case .byEffort, .symptomEasyRun, .startStrength, .runEasy, .reviewRun, .rest: true
        default: false
        }
    }

    /// The choice in force today.
    public var cycleOption: CycleSessionOption? {
        guard let option = cycleToday.option, cycleOptions.contains(option) else { return nil }
        return option
    }

    /// The hero's action on a day with options: the suggestion until the athlete chooses.
    var cycleAction: NextAction? {
        guard !cycleOptions.isEmpty else { return nil }
        let minutes: Int? = if case let .runEasy(minutes) = heroTrainingAction { minutes } else { nil }
        switch cycleOption {
        case nil:
            if case let .startStrength(routine) = heroTrainingAction { return .byEffort(routine) }
            // A race stays the hero; the menu still offers the easy run.
            if racesToday { return nil }
            return .symptomEasyRun(minutes: minutes)
        case .rest: return .rest
        case .easyRun: return .runEasy(minutes: minutes)
        case .keep, .byEffort, .fewerSets: return nil
        }
    }

    private var racesToday: Bool {
        let runs = questionProfile?.goal?.scheduledRuns ?? []
        return runs.contains { $0.day == loadedDay && $0.purpose == .race && !$0.isPostponed }
    }

    public func cycleOptionTitle(_ option: CycleSessionOption) -> String {
        switch option {
        case .keep: L10n.text("Keep the plan")
        case .byEffort: L10n.text("Train by effort")
        case .fewerSets: L10n.text("One set less per exercise")
        case .easyRun: L10n.text("Run easy")
        case .rest: L10n.text("Rest today")
        }
    }

    public var cycleRunNote: String? {
        cycleOption == .easyRun ? L10n.text("Easy, conversational pace, no longer than planned.") : nil
    }

    /// Names the symptom, never the phase, and what was chosen.
    var cycleSymptomReason: String? {
        guard showsTrainingGuidance, readiness.level == .amber,
              CycleSymptomDays.meetsThreshold(cycleToday.symptoms) else { return nil }
        let fatigued = (cycleToday.symptoms?.fatigue ?? 0) >= CycleSymptomDays.threshold
        var lines = readiness.reasons.filter { reason in
            reason == .cycleCramps || reason == .cycleHeadache || (fatigued && reason == .unusualFatigue)
        }.map { text(for: $0) }
        switch cycleOption {
        case .byEffort: lines.append(L10n.text("By effort, at most RPE 7"))
        case .fewerSets: lines.append(L10n.text("One set less per exercise"))
        case .easyRun: lines.append(L10n.text("Easy, conversational pace, no longer than planned."))
        case .keep, .rest, nil: break
        }
        return lines.isEmpty ? nil : lines.joined(separator: " ")
    }

    /// Stores the choice in today's log. The plan is not rewritten.
    public func chooseCycleOption(_ option: CycleSessionOption) async {
        await updateTodayLog({ $0.sessionOption = option }, retry: { [weak self] in
            await self?.chooseCycleOption(option)
        })
    }

    // MARK: Flow question

    public static let flowAnswers: [LoggedFlow] = [.noFlow, .spotting, .light, .medium, .heavy]

    /// One tap saves, keeping the day's other answers, and reloads: the answer can change the advice.
    public func answerPeriodFlow(_ flow: LoggedFlow, now: Date = .now) async {
        let saved = await updateTodayLog({ $0.flow = flow }, retry: { [weak self] in
            await self?.answerPeriodFlow(flow, now: now)
        })
        if saved { await load(now: now) }
    }

    @discardableResult
    private func updateTodayLog(
        _ change: (inout CycleDayLog) -> Void, retry: @escaping @MainActor () async -> Void
    ) async -> Bool {
        guard let cycleLogs, let day = loadedDay else { return false }
        do {
            var log = try await cycleLogs.cycleLogs(in: day...day).last ?? CycleDayLog(day: day)
            change(&log)
            try await cycleLogs.save(log)
            cycleToday.log = log
            choiceSaved()
            return true
        } catch {
            choiceFailed(retry: retry)
            return false
        }
    }

    // MARK: Your week

    /// The period day or the predicted range, as text. Predicted days are never marked.
    public var cycleWeekLine: String? {
        guard showsTrainingGuidance else { return nil }
        if let day = cycleToday.facts.periodDay { return L10n.format("Period day {1}", day) }
        guard let range = cycleToday.facts.nextPeriod else { return nil }
        return L10n.format("Next period: between {1} and {2}", date(range.lowerBound), date(range.upperBound))
    }
}
