import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

extension TodayModel {
    /// A soft "good day for an easy run" on a rest day with a good window. `nil` when anything holds a run back
    /// (red light, symptoms, a run or session already done, legs just worked) or the athlete said "Not today".
    public var runOffer: RunOffer? {
        guard showsTrainingGuidance, let today = loadedDay, dismissedRunOfferDay != today,
              runningOption?.offersEasyRun == true,
              scheduledRunsToday.isEmpty, scheduledStrengthToday == nil, doneToday == nil else { return nil }
        return RunOffer.make(.init(
            windows: runWindows, today: today, routine: movementRoutine, companionSlots: runCompanionSlots,
            progression: runProgression, legResponse: checkIn?.legResponse, calendar: calendar, format: format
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

    func easyRunEffortText(_ comparison: EasyRunEffortComparison.Result) -> String {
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

    // swiftlint:disable:next function_parameter_count
    func loadRunningPlan(
        goal: TrainingGoal?, effortReports: [RunEffortReport], today: CalendarDay, now: Date, runs: [RunActivity],
        runningBreak: DetectedDeload?, runReadFailed: Bool, lowerBody: LowerBodyLoad.Level,
        rotation: RotationProjection?, blocks: [TrainingBlock]
    ) {
        // Runs another source did read are still asked about when one source fails (#1089).
        runEffortPrompt = profiles != nil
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
        runWindows = RunOffer.applyingSchedule(
            to: rotation?.runWindows(from: today, calendar: calendar) ?? [], today: today,
            schedule: .init(runs: schedule, strength: goal?.scheduledStrength ?? [], targetDay: goal?.targetDate),
            calendar: calendar
        )
        scheduledRunsToday = schedule.filter { $0.day == today }
            .map { ScheduledTrainingRow.run($0, format: format, calendar: calendar) }
        runPainPrompt = running?.aimsForPainFree == true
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
            let windowReason = runWindows.first { $0.day == today && $0.quality != .avoid }.map {
                RunOffer.windowReason($0.reason, legResponse: checkIn?.legResponse)
            }
            runningOption = RunningOption(
                goal: goal, decision: decision, hasRunToday: !scheduledRunsToday.isEmpty,
                lowerBody: lowerBody, progression: progression, windowReason: windowReason,
                calendar: calendar, format: format, rotation: rotation
            )
        }
    }

    /// Every answer known for the goal's runs: those stored with planned entries and those stored by run.
    func painReports(of goal: TrainingGoal?) -> [RunPainReport] {
        (goal?.scheduledRuns.compactMap { $0.completion?.painReport } ?? []) + (goal?.runPainReports ?? [])
    }

    /// Saves the answers for a run Today asked about. A run linked to a planned entry keeps them there; any other
    /// run stores them by run. Severities are 0–10; `settledByMorning` applies only when there was pain.
    @discardableResult
    public func saveRunPain(
        _ prompt: RunPainPrompt, during: Int?, after: Int?, settledByMorning: Bool?, now: Date = .now
    ) async -> Bool {
        guard let profiles else { return false }
        var report = prompt.report
        switch prompt.question {
        case .severity: report.answer(during: during, after: after, settledByMorning: settledByMorning)
        case .settled:
            report.answer(during: report.severityDuring, after: report.severityAfter,
                          settledByMorning: settledByMorning)
        }
        do {
            try await profiles.updateProfile { [report] profile in
                guard var goal = profile.goal else { throw CancellationError() }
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
            }
        } catch { return false }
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
        guard let profiles else { return false }
        let effort = RunEffortReport(
            prompt.report.asActivity, sessionRPE: rpe, skipped: rpe == nil ? true : nil,
            easyRunProtocol: rpe == nil ? nil : easyRunProtocol,
            conditionsComparable: rpe == nil ? nil : conditionsComparable,
            progressionComparable: rpe == nil ? nil : progressionComparable
        )
        guard (try? await profiles.updateProfile { $0.record(effort) }) != nil else { return false }
        await load(now: now)
        return true
    }

    /// Replaces today's planned run with the easy run Today proposed. The entry keeps its identity and dates.
    public func applyRunningAdjustment(now: Date = .now) async {
        guard let adjustment = runningOption?.adjustment else { return }
        await saveRunningAdjustment(adjustment, now: now)
    }

    private func saveRunningAdjustment(_ adjustment: RunningOption.Adjustment, now: Date) async {
        guard let profiles else { return }
        let today = CalendarDay(now, calendar: calendar)
        let tomorrow = today.adding(days: 1, calendar: calendar)
        do {
            try await profiles.updateProfile { profile in
                guard var goal = profile.goal else { throw CancellationError() }
                var schedule = goal.scheduledRuns
                guard adjustment.original.day == today, let index = schedule.firstIndex(of: adjustment.original),
                      goal.targetDate.map({ !(today...tomorrow).contains($0) }) ?? true,
                      !schedule.contains(where: { other in
                          other.id != adjustment.runID && !other.isPostponed
                              && (other.day == today || (other.day == tomorrow && other.purpose == .race))
                      }) else { throw CancellationError() }
                schedule[index] = adjustment.original.easingTo(minutes: adjustment.minutes)
                goal.setRunningSchedule(schedule)
                profile.goal = goal
            }
        } catch is CancellationError {
            choiceChanged(now: now)
            return
        } catch {
            choiceFailed { [weak self] in await self?.saveRunningAdjustment(adjustment, now: now) }
            return
        }
        choiceSaved()
        await load(now: now)
    }

    /// Keeps the planned run as scheduled and stops proposing a change for the rest of today. Nothing is saved.
    public func keepPlannedRun(now: Date = .now) {
        choiceSaved()
        keptPlannedRunDay = CalendarDay(now, calendar: calendar)
        runningOption = nil
        if case .runEasy = heroTrainingAction { heroTrainingAction = .reviewRun }
    }
}
