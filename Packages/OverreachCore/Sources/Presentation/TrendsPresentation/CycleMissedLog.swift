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
    struct Starts {
        let days: [CalendarDay]
        /// `false` after a failed read of one source.
        let isComplete: Bool
    }

    /// The starts around `day` in the merged bleeding (`LoggedCycleSource`), as a start may come from Apple Health
    /// alone; `nil` when nothing can be read.
    static func starts(
        around day: CalendarDay, cycle: any CycleSource, profile: AthleteProfile?
    ) async -> Starts? {
        let span = CycleRecord.years * 366
        guard let reading = try? await cycle.cycleReading(in: day.adding(days: -span)...day.adding(days: span))
        else { return nil }
        // Compare observed starts even on two equally partial reads. The completeness flag
        // still prevents comparison across a failed and a successful source read.
        let history = CycleHistory(
            events: reading.events, pausedUntil: profile?.cyclePausedUntil,
            contraceptionStopDay: profile?.contraceptionStopDay,
            on: day.adding(days: span)
        )
        return Starts(days: history.starts, isComplete: reading.isComplete)
    }

    /// Takes back `.missedLog` from the start after `day`, when `day` has just become a start.
    static func reopen(
        after day: CalendarDay, startsBefore before: Starts, cycle: any CycleSource,
        logs: any CycleLogRepository, profile: AthleteProfile?
    ) async {
        // A source read only one of the two times would make an old start look new.
        guard !before.days.contains(day), let now = await starts(around: day, cycle: cycle, profile: profile),
              now.isComplete == before.isComplete, now.days.contains(day),
              let next = now.days.first(where: { $0 > day }),
              var closing = try? await logs.cycleLogs(in: next...next).first, closing.longCycle == .missedLog
        else { return }
        closing.longCycle = nil
        // Failing leaves that cycle out of the estimate, as before.
        if closing == CycleDayLog(day: next) {
            try? await logs.deleteCycleLog(on: next)
        } else {
            try? await logs.save(closing)
        }
    }
}
