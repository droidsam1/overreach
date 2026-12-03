import Domain
import Foundation
import PresentationKit

public struct RunningGoalResultRow: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let result: PlannedRunCompletion
    public let date: String
    public let summary: String
    public let painStatus: String
    public let meetsGoal: Bool
    /// Only for a goal that needs continuous running: what the recording shows about walk breaks.
    public let continuityStatus: String?
    /// The recording has no run/walk data and the goal reads continuity: ask whether the athlete walked.
    public let asksContinuity: Bool
}

public struct RunningGoalProgress: Hashable, Sendable {
    public let goal: String
    public let status: String
    public let rows: [RunningGoalResultRow]

    init(goal: RunningGoal, schedule: [PlannedRun], calendar: Calendar, format: Format = Format()) {
        self.goal = goal.displayName(format: format)
        let dateStyle = Date.FormatStyle(locale: format.locale, calendar: calendar, timeZone: calendar.timeZone)
            .day().month(.abbreviated).year()
        rows = schedule.sorted { $0.day > $1.day }.compactMap { entry in
            guard let result = entry.completion else { return nil }
            let distance = result.distanceMeters.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
                .map { format.number($0 / 1_000, maxFractionDigits: 3) + " km" }
                ?? L10n.text("Distance unavailable")
            let elapsed = result.durationSeconds
            let time = elapsed.isFinite && elapsed > 0 && elapsed < 7 * 86_400
                ? " · " + format.minutesAndSeconds(Int(elapsed.rounded(.up))) : ""
            let pain: String
            if let worst = result.painReport.worstSeverity, worst > 0 {
                pain = result.settledByMorning == true
                    ? L10n.format("Pain up to {1}/10, settled by morning", worst)
                    : L10n.format("Pain up to {1}/10, not settled by morning", worst)
            } else if result.painDuring == true || result.painAfter == true {
                pain = L10n.text("Pain reported")
            } else if result.painDuring == false && result.painAfter == false {
                pain = L10n.text("Pain-free during and after")
            } else {
                pain = L10n.text("Pain report incomplete")
            }
            let asks = (goal.requiresContinuousRunning || goal.aimsForPainFree)
                && result.longestContinuousRunMeters == nil
            let continuity = Self.continuity(of: result, goal: goal, format: format)
            return RunningGoalResultRow(id: entry.id, result: result,
                                        date: entry.day.startDate(in: calendar).formatted(dateStyle),
                                        summary: distance + time, painStatus: pain, meetsGoal: goal.isMet(by: result),
                                        continuityStatus: continuity, asksContinuity: asks)
        }
        status = rows.contains(where: \.meetsGoal) ? L10n.text("Goal confirmed by a linked run")
            : L10n.text("Goal not yet confirmed by linked runs")
    }

    private static func continuity(of result: PlannedRunCompletion, goal: RunningGoal, format: Format) -> String? {
        if let measured = result.longestContinuousRunMeters {
            return goal.requiresContinuousRunning
                ? L10n.format("Longest run without walking: {1} km",
                              format.number(measured / 1_000, maxFractionDigits: 2))
                : nil
        }
        switch result.declaredContinuous {
        case true: return L10n.text("You said you ran it without walking")
        case false: return L10n.text("You said you walked part of it")
        default: return goal.requiresContinuousRunning ? L10n.text("Continuous running not recorded") : nil
        }
    }
}
