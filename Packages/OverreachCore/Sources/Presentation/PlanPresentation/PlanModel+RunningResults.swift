import Analytics
import Domain
import Foundation
import PresentationKit
import TrainingServices

private struct LinkedRunChanged: Error {}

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
        let attempt = DiagnosticAttempt(.planSave, sink: diagnostics)
        do {
            try await profiles.updateProfile { stored in
                guard var goal = stored.goal, goal.kind == .hybrid, goal.running != nil else {
                    throw CancellationError()
                }
                var schedule = goal.scheduledRuns
                guard let index = schedule.firstIndex(where: { $0.id == row.id }),
                      var result = schedule[index].completion,
                      result.activityID == row.result.activityID, result.source == row.result.source,
                      result.startedAt == row.result.startedAt else { throw LinkedRunChanged() }
                result.painDuring = during
                result.painAfter = after
                // Yes/no answers have no severity: drop an older one so it never contradicts them.
                result.severityDuring = report?.severityDuring
                result.severityAfter = report?.severityAfter
                result.settledByMorning = report?.settledByMorning
                result.declaredContinuous = continuous
                schedule[index] = schedule[index].updatingCompletion(result)
                goal.setRunningSchedule(schedule)
                stored.goal = goal
            }
            profile = (try? await profiles.profile()) ?? profile
            savedChangeCount += 1
            errorMessage = nil
            await attempt.finish(.succeeded)
            return true
        } catch is CancellationError {
            await attempt.finish(.cancelled)
            return false
        } catch is LinkedRunChanged {
            await attempt.finish(.failed(reason: .conflict))
            errorMessage = L10n.text("The linked run changed. Open progress again and retry.")
            return false
        } catch {
            await attempt.finish(.failed(reason: .persistence))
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
        let mark = candidate.mark
        await saveTimeTrials { marks in
            if !marks.contains(mark) { marks.append(mark) }
        }
    }

    /// Takes back every time-trial mark.
    public func clearTimeTrials() async {
        await saveTimeTrials { $0.removeAll() }
    }

    private func saveTimeTrials(_ change: @escaping @Sendable (inout [RunMark]) -> Void) async {
        guard showsRunningCalendar, !isSavingProfile else { return }
        isSavingProfile = true
        defer { isSavingProfile = false }
        let attempt = DiagnosticAttempt(.planSave, sink: diagnostics)
        do {
            try await profiles.updateProfile { stored in
                var marks = stored.timeTrialRuns ?? []
                change(&marks)
                stored.timeTrialRuns = marks.isEmpty ? nil : marks
            }
            profile = (try? await profiles.profile()) ?? profile
            savedChangeCount += 1
            errorMessage = nil
            await attempt.finish(.succeeded)
        } catch {
            await attempt.finish(error is CancellationError ? .cancelled : .failed(reason: .persistence))
            errorMessage = L10n.text("Could not save your plan. Try again.")
        }
    }
}
