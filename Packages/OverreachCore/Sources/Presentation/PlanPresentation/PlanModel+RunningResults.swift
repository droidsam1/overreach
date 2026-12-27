import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

extension PlanModel {
    public var runningGoalProgress: RunningGoalProgress? {
        guard showsRunningCalendar, let goal = profile.goal, let running = goal.running else { return nil }
        return RunningGoalProgress(goal: running, schedule: goal.scheduledRuns, calendar: calendar)
    }

    public func saveRunningPain(_ row: RunningGoalResultRow, during: Bool?, after: Bool?) async -> Bool {
        await saveRunningPain(row, during: during, after: after, report: nil,
                              continuous: row.result.declaredContinuous)
    }

    private func saveRunningPain(
        _ row: RunningGoalResultRow, during: Bool?, after: Bool?, report: RunPainReport?, continuous: Bool?
    ) async -> Bool {
        guard showsRunningCalendar, !isSavingProfile else { return false }
        isSavingProfile = true
        defer { isSavingProfile = false }
        do {
            var updated = try await profiles.profile()
            guard var goal = updated.goal, goal.kind == .hybrid, goal.running != nil else { return false }
            var schedule = goal.scheduledRuns
            guard let index = schedule.firstIndex(where: { $0.id == row.id }), var result = schedule[index].completion,
                  result.activityID == row.result.activityID, result.source == row.result.source,
                  result.startedAt == row.result.startedAt else {
                errorMessage = L10n.text("The linked run changed. Open progress again and retry.")
                return false
            }
            result.painDuring = during
            result.painAfter = after
            // Yes/no answers have no severity: drop an older one so it never contradicts them.
            result.severityDuring = report?.severityDuring
            result.severityAfter = report?.severityAfter
            result.settledByMorning = report?.settledByMorning
            result.declaredContinuous = continuous
            schedule[index] = schedule[index].updatingCompletion(result)
            goal.setRunningSchedule(schedule)
            updated.goal = goal
            try await profiles.save(updated)
            savedChangeCount += 1
            profile = updated
            errorMessage = nil
            return true
        } catch {
            errorMessage = L10n.text("Could not save your plan. Try again.")
            return false
        }
    }

    /// Saves 0–10 pain for the run, whether it settled by the next morning (#256) and, for a recording without
    /// run/walk data, whether the athlete ran it all without walking.
    public func saveRunningPain(
        _ row: RunningGoalResultRow, severityDuring: Int?, severityAfter: Int?, settledByMorning: Bool?,
        declaredContinuous: Bool? = nil
    ) async -> Bool {
        var report = row.result.painReport
        report.answer(during: severityDuring, after: severityAfter, settledByMorning: settledByMorning)
        return await saveRunningPain(row, during: report.painDuring, after: report.painAfter, report: report,
                                     continuous: row.asksContinuity ? declaredContinuous
                                         : row.result.declaredContinuous)
    }

    /// Marks a recent run as the athlete's 12-minute time trial. Paces then come from it (ADR-0062).
    public func markTimeTrial(_ candidate: TimeTrialOffer.Candidate) async {
        await saveTimeTrials { marks in
            if !marks.contains(candidate.mark) { marks.append(candidate.mark) }
        }
    }

    /// Takes back every time-trial mark.
    public func clearTimeTrials() async {
        await saveTimeTrials { $0.removeAll() }
    }

    private func saveTimeTrials(_ change: (inout [RunMark]) -> Void) async {
        guard showsRunningCalendar, !isSavingProfile else { return }
        isSavingProfile = true
        defer { isSavingProfile = false }
        do {
            var updated = try await profiles.profile()
            var marks = updated.timeTrialRuns ?? []
            change(&marks)
            updated.timeTrialRuns = marks.isEmpty ? nil : marks
            try await profiles.save(updated)
            savedChangeCount += 1
            profile = updated
            errorMessage = nil
        } catch {
            errorMessage = L10n.text("Could not save your plan. Try again.")
        }
    }
}
