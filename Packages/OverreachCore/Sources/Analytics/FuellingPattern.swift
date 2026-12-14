import Domain
import Foundation

/// Optional recovery context only. No output here can alter a training load (ADR-0059).
public enum FuellingPattern {
    public enum Reason: Hashable, Sendable {
        case bodyMassDecline, lowEnergy, flatOrFallingPerformance, persistentHRVDeviation, irregularCycle

        public var evidence: EvidenceReference {
            EvidenceReference(key: "fuelling-pattern-cue", level: .heuristic)
        }
    }

    /// One baseline comparison per day, computed by the existing recovery rules. Nil means unavailable.
    /// Resting HR is deliberately absent: it cannot supply an independent signal.
    public struct HRVDay: Sendable {
        public let day: CalendarDay
        public let isDeviating: Bool?

        public init(day: CalendarDay, isDeviating: Bool?) {
            self.day = day
            self.isDeviating = isDeviating
        }
    }

    public struct Result: Equatable, Sendable {
        public let reasons: [Reason]
        /// Missing channels stay visible to callers; the cue never claims high confidence.
        public let unavailable: [Reason]
        public let evidence: EvidenceReference
    }

    /// Performance must be a current, comparable 4-week (or longer) assessment from PerformanceTrend.
    /// Persistence is a heuristic: at least half the observed days in EACH fortnight, with at least
    /// 2 energy answers / 7 HRV comparisons per fortnight. Duplicate days cannot inflate coverage.
    /// Intentional weight change hides only the mass signal; available mass remains a prerequisite.
    /// Menstrual referral indicators take precedence over a fuelling cue, independent of body mass.
    public static func evaluate(
        enabled: Bool, readings: [BodyMassReading], checkIns: [CheckIn], hrv: [HRVDay],
        performance: PerformanceTrend.Label = .insufficientEvidence,
        cycle: MenstrualRedFlags.History? = nil, intentionalChangeUntil: CalendarDay? = nil,
        on day: CalendarDay, calendar: Calendar = .current
    ) -> Result? {
        guard enabled, let mass = BodyMassTrend.evaluate(readings: readings, on: day, calendar: calendar) else {
            return nil
        }
        if let cycle, !MenstrualRedFlags.evaluate(cycle, on: day, calendar: calendar).isEmpty { return nil }
        let energyDays = checkIns.compactMap { checkIn -> (CalendarDay, Bool)? in
            guard let energy = checkIn.energy, (1...5).contains(energy) else { return nil }
            return (checkIn.day, energy <= 2)
        }
        let deviations = hrv.compactMap { item in item.isDeviating.map { (item.day, $0) } }
        let signals: [(reason: Reason, present: Bool?)] = [
            (.bodyMassDecline, mass.isDeclining && (intentionalChangeUntil.map { day > $0 } ?? true)),
            (.lowEnergy, persistent(energyDays, minimum: 2, on: day, calendar: calendar)),
            (.flatOrFallingPerformance, performanceSignal(performance)),
            (.persistentHRVDeviation, persistent(deviations, minimum: 7, on: day, calendar: calendar)),
            (.irregularCycle, cycleSignal(cycle, on: day, calendar: calendar)),
        ]
        let reasons = signals.filter { $0.present == true }.map(\.reason)
        let unavailable = signals.filter { $0.present == nil }.map(\.reason)
        guard reasons.count >= 3 else { return nil }
        return Result(
            reasons: reasons, unavailable: unavailable,
            evidence: EvidenceReference(key: "fuelling-pattern-cue", level: .heuristic)
        )
    }

    private static func performanceSignal(_ performance: PerformanceTrend.Label) -> Bool? {
        switch performance {
        case .declining, .possiblePlateau, .withinVariability, .stable: true
        case .insufficientEvidence: nil
        case .improving: false
        }
    }

    private static func cycleSignal(
        _ cycle: MenstrualRedFlags.History?, on day: CalendarDay, calendar: Calendar
    ) -> Bool? {
        guard let cycle, cycle.isApplicable,
              cycle.coveredFrom <= day.adding(days: -27, calendar: calendar),
              let estimate = CyclePhaseEstimator.estimate(
                  on: day, events: cycle.events.filter { $0.day >= cycle.coveredFrom },
                  mode: cycle.mode, calendar: calendar
              ) else { return nil }
        return estimate.reasons.contains(.overdue) || estimate.reasons.contains(.irregularCycles)
    }

    private static func persistent(
        _ points: [(CalendarDay, Bool)], minimum: Int, on day: CalendarDay, calendar: Calendar
    ) -> Bool? {
        // Conflicting duplicate observations are conservatively counted as a non-signal.
        let days = Dictionary(grouping: points, by: { $0.0 }).mapValues { $0.allSatisfy { $0.1 } }
        var flags: [Bool] = []
        for offset in [0, 14] {
            let end = day.adding(days: -offset, calendar: calendar)
            let start = end.adding(days: -13, calendar: calendar)
            let values = days.filter { $0.key >= start && $0.key <= end }.map(\.value)
            guard values.count >= minimum else { return nil }
            flags.append(values.filter { $0 }.count * 2 >= values.count)
        }
        return flags.allSatisfy { $0 }
    }
}
