import Analytics
import Domain
import Foundation

extension ContextPack {
    /// What the cycle log says, shared only when the athlete includes cycle data (ADR-0078 §8, off by default).
    /// It holds no fertile window, LH test, bleeding day, flow, sign or note.
    public struct Cycle: Codable, Hashable, Sendable {
        /// 1 is the first day of the latest period, on `period.to`. Natural cycle only.
        public var cycleDay: Int?
        /// `menstrual`, `follicular`, `luteal` or `lateLuteal`, counted from period dates. An estimate.
        public var estimatedPhase: String?
        /// `regular`, `irregular` or `notEnoughData`. Natural cycle only.
        public var regularity: String?
        /// With `irregular`: `lengthOutOfRange`, `variableLength`, `longBleeding`.
        public var irregularReasons: [String]?
        /// Days of the period with logged symptoms, oldest first.
        public var symptoms: [SymptomDay]?
    }

    /// Each symptom 0 (none) to 3 (severe); absent when not answered.
    public struct SymptomDay: Codable, Hashable, Sendable {
        public var date: String
        public var cramps: Int?
        public var fatigue: Int?
        public var headache: Int?
        public var bloating: Int?
    }
}

/// Builds the cycle part of the context. Pure; `docs/design/cycle-implementation.md` S12.
public enum ContextCycleBuilder {
    /// - Returns: `nil` with tracking off or nothing to say.
    public static func build(
        profile: AthleteProfile, reading: CycleReading, logs: [CycleDayLog], period: ClosedRange<CalendarDay>,
        calendar: Calendar = .current
    ) -> ContextPack.Cycle? {
        guard profile.readsCycleData else { return nil }
        let today = period.upperBound
        // LH tests are dropped first, so nothing shared can follow from one.
        let untested = logs.map { log in
            var copy = log
            copy.lhTest = nil
            return copy
        }
        let history = CycleHistory(
            events: reading.events, logs: untested, pausedUntil: profile.cyclePausedUntil,
            contraceptionStopDay: profile.contraceptionStopDay,
            isComplete: reading.isComplete, on: today, calendar: calendar
        )
        var result = ContextPack.Cycle()
        if profile.tracksNaturalCycle, reading.isComplete {
            addPhase(to: &result, history: history, mode: profile.cycleTracking, calendar: calendar)
            let referral = CycleReferral.Input(
                today: today, mode: profile.cycleTracking, events: reading.events, logs: untested,
                isComplete: true, birthYear: profile.birthYear,
                pregnancyOrBreastfeeding: profile.isPregnantOrBreastfeeding,
                noPeriodForAYear: profile.noPeriodForAYear,
                cycleRecordsCompleteFrom: profile.fuellingContext?.cycleRecordsCompleteFrom,
                previouslyIrregular: profile.fuellingContext?.previouslyIrregular ?? false,
                pausedUntil: profile.cyclePausedUntil,
            contraceptionStopDay: profile.contraceptionStopDay
            )
            addRegularity(to: &result, history: history, input: referral, calendar: calendar)
        }
        let symptoms = history.logs.filter { period.contains($0.day) }.compactMap(symptomDay)
        result.symptoms = symptoms.isEmpty ? nil : symptoms
        return result == ContextPack.Cycle() ? nil : result
    }

    /// The cycle day and the phase the Cycle screen would show from dates alone.
    private static func addPhase(
        to result: inout ContextPack.Cycle, history: CycleHistory, mode: CycleTrackingMode, calendar: Calendar
    ) {
        guard let estimate = CyclePhaseEstimator.estimate(
            on: history.today, events: history.cycleEvents, logs: history.logs, mode: mode, calendar: calendar
        ) else { return }
        result.cycleDay = estimate.cycleDay
        // With a length left out of the estimate, only an observed period is named.
        guard history.recent.allSatisfy(\.isUsable) || estimate.phase == .menstrual,
              estimate.phase != .unknown, estimate.phase != .ovulatory else { return }
        result.estimatedPhase = estimate.phase.rawValue
    }

    private static func addRegularity(
        to result: inout ContextPack.Cycle, history: CycleHistory, input: CycleReferral.Input, calendar: Calendar
    ) {
        switch CycleRegularity.assess(
            history: history, birthYear: input.birthYear, mode: input.mode, calendar: calendar
        ) {
        case .regular:
            // "Regular" is never said beside a referral (S8).
            let referral = CycleReferral.evaluate(input, calendar: calendar)
            if referral.urgent.isEmpty, referral.discussion.isEmpty { result.regularity = "regular" }
        case .irregular(let reasons):
            result.regularity = "irregular"
            result.irregularReasons = reasons.map { reason in
                switch reason {
                case .lengthOutOfRange: "lengthOutOfRange"
                case .variableLength: "variableLength"
                case .longBleeding: "longBleeding"
                }
            }
        case .notEnoughData:
            result.regularity = "notEnoughData"
        case .notApplicable:
            break
        }
    }

    private static func symptomDay(_ log: CycleDayLog) -> ContextPack.SymptomDay? {
        guard let symptoms = log.symptoms, symptoms != CycleSymptoms() else { return nil }
        return .init(
            date: log.day.description, cramps: symptoms.cramps, fatigue: symptoms.fatigue,
            headache: symptoms.headache, bloating: symptoms.bloating
        )
    }
}
