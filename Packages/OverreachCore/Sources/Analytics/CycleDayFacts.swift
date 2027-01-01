import Domain
import Foundation

/// What Today needs to know about the cycle on one day (`docs/design/cycle-implementation.md` S8, S9). Pure function.
public struct CycleDayFacts: Hashable, Sendable {
    /// While any of these is true, Today shows the referral and no training suggestion.
    public var urgent: [CycleReferral.Urgent] = []
    /// The one-tap flow question has something to ask.
    public var asksFlow = false
    /// Day of the period observed today, from 1. Natural cycle and a complete read only.
    public var periodDay: Int?
    /// The predicted next period, when today's period day is not shown. Natural cycle only.
    public var nextPeriod: ClosedRange<CalendarDay>?

    public init() {}

    public static func evaluate(_ input: CycleReferral.Input, calendar: Calendar = .current) -> CycleDayFacts {
        var facts = CycleDayFacts()
        guard input.mode != .off else { return facts }
        facts.urgent = CycleReferral.evaluate(input, calendar: calendar).urgent
        let history = CycleHistory(
            events: input.events, logs: input.logs, pausedUntil: input.pausedUntil,
            contraceptionStopDay: input.contraceptionStopDay,
            isComplete: input.isComplete,
            on: input.today, calendar: calendar
        )
        let natural = input.mode == .naturalCycle && !input.pregnancyOrBreastfeeding
        var predicted: ClosedRange<CalendarDay>?
        if natural, case .range(let range) = NextPeriodPrediction.predict(
            history: history, birthYear: input.birthYear, mode: input.mode, calendar: calendar
        ).result {
            predicted = range.dates
        }
        if natural, input.isComplete,
           let run = CycleHistory(events: history.cycleEvents, on: input.today, calendar: calendar)
               .bleedingRuns(calendar: calendar).last(where: { $0.contains(input.today) }) {
            facts.periodDay = CyclePhaseEstimator.days(from: run.lowerBound, to: input.today, calendar: calendar) + 1
        }
        if facts.periodDay == nil { facts.nextPeriod = predicted }
        let answered = input.logs.contains { $0.day == input.today && $0.flow != nil }
        let yesterday = input.today.adding(days: -1, calendar: calendar)
        facts.asksFlow = !answered
            && (input.events.contains { $0.day == yesterday } || predicted?.contains(input.today) == true)
        return facts
    }
}
