import Domain
import Foundation

/// Referral indicators, never a diagnosis or a training prescription (`menstrual-red-flag`).
public enum MenstrualRedFlags {
    public enum Reason: Hashable, Sendable {
        case absentPeriods, fewerThanFivePeriods, repeatedLongCycles

        public var evidence: EvidenceReference { MenstrualRedFlags.evidence }
    }

    public enum Exclusion: Hashable, Sendable {
        case hormonalContraception, pregnancy, breastfeeding, menopause
    }

    public struct History: Sendable {
        public var mode: CycleTrackingMode
        public var events: [MenstrualEvent]
        /// Start of continuous, confirmed tracking. Missing imports are not confirmed absence of bleeding.
        public var coveredFrom: CalendarDay
        public var previouslyIrregular: Bool
        public var exclusions: Set<Exclusion>

        public init(
            mode: CycleTrackingMode, events: [MenstrualEvent], coveredFrom: CalendarDay,
            previouslyIrregular: Bool = false, exclusions: Set<Exclusion> = []
        ) {
            self.mode = mode
            self.events = events
            self.coveredFrom = coveredFrom
            self.previouslyIrregular = previouslyIrregular
            self.exclusions = exclusions
        }

        public var isApplicable: Bool { mode == .naturalCycle && exclusions.isEmpty }
    }

    public static let evidence = EvidenceReference(key: "menstrual-red-flag", level: .limited)

    public static func evaluate(
        _ history: History, on day: CalendarDay, calendar: Calendar = .current
    ) -> [Reason] {
        guard history.isApplicable, history.coveredFrom <= day else { return [] }
        let starts = CyclePhaseEstimator.cycleStarts(
            events: history.events.filter { $0.day >= history.coveredFrom && $0.day <= day }, calendar: calendar
        )
        var reasons: [Reason] = []
        let months = history.previouslyIrregular ? 6 : 3
        let absenceStart = starts.last ?? history.coveredFrom
        if let threshold = calendar.date(byAdding: .month, value: months, to: absenceStart.startDate(in: calendar)),
           day >= CalendarDay(threshold, calendar: calendar) {
            reasons.append(.absentPeriods)
        }
        let yearStart = calendar.date(byAdding: .year, value: -1, to: day.startDate(in: calendar))
            .map { CalendarDay($0, calendar: calendar) } ?? day
        if history.coveredFrom <= yearStart, starts.filter({ $0 > yearStart }).count < 5 {
            reasons.append(.fewerThanFivePeriods)
        }
        let recent = starts.filter { $0 >= yearStart }
        let lengths = zip(recent, recent.dropFirst()).map {
            CyclePhaseEstimator.days(from: $0, to: $1, calendar: calendar)
        }
        // Two consecutive completed cycles; a single long gap is not labelled a repeated pattern.
        if lengths.suffix(2).count == 2, lengths.suffix(2).allSatisfy({ $0 > 35 }) {
            reasons.append(.repeatedLongCycles)
        }
        return reasons
    }
}
