import Analytics
import Domain
import Foundation
import PresentationKit

/// "Did you miss logging a period?" about a long cycle (`cycle-prediction-interval`, spec S5). The answer is
/// stored in `longCycle` on the start that closes that cycle.
extension CycleModel {
    public struct MissedLogQuestion: Identifiable, Equatable, Sendable {
        /// The start that closes the long cycle.
        public let id: CalendarDay
        public let text: String
    }

    func missedLogQuestions(
        _ record: CycleRecord, history: CycleHistory, dates: CycleDateText
    ) -> [MissedLogQuestion] {
        guard record.isNaturalCycle, !record.profile.isPregnantOrBreastfeeding else { return [] }
        return history.missedLogQuestions.map { length in
            MissedLogQuestion(
                id: length.end,
                text: L10n.format(
                    "{1} days between the periods of {2} and {3}. Did you miss logging a period?",
                    length.days, dates(length.start), dates(length.end)
                )
            )
        }
    }

    /// `.missedLog` keeps the cycle out of the estimate; `.realCycle` counts it. Reads the screen again.
    public func answer(_ answer: LongCycleAnswer, to question: MissedLogQuestion) async {
        do {
            var log = try await logs.cycleLogs(in: question.id...question.id).first ?? CycleDayLog(day: question.id)
            log.longCycle = answer
            try await logs.save(log)
            answerError = nil
        } catch {
            answerError = L10n.text("Could not save your answer. Try again.")
        }
        await load()
    }
}

/// A period added inside a cycle answered "I missed one" splits it, so that answer no longer describes the cycle
/// that closes there.
enum MissedLogAnswer {
    /// The starts the log itself shows; `nil` when it cannot be read.
    static func loggedStarts(_ logs: any CycleLogRepository) async -> (starts: [CalendarDay], logs: [CycleDayLog])? {
        let everything = CalendarDay(year: 1900, month: 1, day: 1)...CalendarDay(year: 9999, month: 12, day: 31)
        guard let stored = try? await logs.cycleLogs(in: everything) else { return nil }
        let events = CycleLogMerge.events(health: [], logs: stored)
        return (CyclePhaseEstimator.cycleStarts(events: events), stored)
    }

    /// Takes back `.missedLog` from the start after `day`, when `day` has just become a start.
    static func reopen(after day: CalendarDay, startsBefore: [CalendarDay], logs: any CycleLogRepository) async {
        guard !startsBefore.contains(day), let now = await loggedStarts(logs), now.starts.contains(day),
              let next = now.starts.first(where: { $0 > day }),
              var closing = now.logs.first(where: { $0.day == next }), closing.longCycle == .missedLog
        else { return }
        closing.longCycle = nil
        // Failing leaves that cycle out of the estimate, as before.
        try? await logs.save(closing)
    }
}
