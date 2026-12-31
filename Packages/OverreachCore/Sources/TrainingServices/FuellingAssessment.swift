import Analytics
import Domain
import Foundation

/// Shared optional recovery context for Today and Assistant. Never changes training loads.
public struct FuellingAssessment: Sendable {
    public let cue: FuellingPattern.Result?
    public let menstrualFlags: [MenstrualRedFlags.Reason]
    public let reportedConcern: Bool
    public var needsClinician: Bool { reportedConcern || !menstrualFlags.isEmpty }

    public init(
        enabled: Bool, reportedConcern: Bool = false, readings: [BodyMassReading], checkIns: [CheckIn],
        hrv: [FuellingPattern.HRVDay], performance: PerformanceTrend.Label = .insufficientEvidence,
        cycle: MenstrualRedFlags.History? = nil, intentionalChangeUntil: CalendarDay? = nil,
        on day: CalendarDay, calendar: Calendar = .current
    ) {
        self.reportedConcern = reportedConcern
        menstrualFlags = cycle.map { MenstrualRedFlags.evaluate($0, on: day, calendar: calendar) } ?? []
        cue =
            reportedConcern || !menstrualFlags.isEmpty
            ? nil
            : FuellingPattern.evaluate(
                enabled: enabled, readings: readings, checkIns: checkIns, hrv: hrv, performance: performance,
                cycle: cycle, intentionalChangeUntil: intentionalChangeUntil, on: day, calendar: calendar
            )
    }
}

extension TrainingRecordLoader.Snapshot {
    public func fuellingAssessment(
        profile: AthleteProfile?, source: (any BodyMassSource)?, now: Date,
        calendar: Calendar = .current
    ) async -> FuellingAssessment {
        let day = CalendarDay(now, calendar: calendar)
        let preferences = profile?.fuellingContext ?? .init()
        let enabled = profile?.bodyMassTrendEnabled == true && !preferences.cuesDisabled
        let readings =
            enabled
            ? (try? await source?.bodyMassReadings(in: day.adding(days: -27, calendar: calendar)...day)) ?? [] : []
        let cycle: MenstrualRedFlags.History? = preferences.cycleRecordsCompleteFrom.flatMap { first in
            // An incomplete history would read missing bleeding as absent periods.
            guard let context = record.cycle, context.isComplete, !preferences.pregnancyOrBreastfeeding else {
                return nil
            }
            return .init(
                mode: context.mode, events: context.events,
                coveredFrom: max(first, profile?.cyclePausedUntil ?? first),
                previouslyIrregular: preferences.previouslyIrregular
            )
        }
        let attributed = Set(allCheckIns.filter { $0.deviationCause?.isExplanation == true }.map(\.day))
        let hrv: [FuellingPattern.HRVDay] = (0..<28).map { offset in
            let date = day.adding(days: -offset, calendar: calendar)
            let readiness = ReadinessAssessment.assess(
                today: date, history: record.metrics.filter { $0.day <= date }, checkIn: nil,
                profile: profile, cycle: record.cycle, calendar: calendar
            )
            let available = readiness.hrvInput?.status == .compared
            let deviating =
                readiness.hrvInput?.outcome == .below
                && !readiness.reasons.contains(.hrvMayReflectCycle) && !attributed.contains(date)
            return .init(day: date, isDeviating: available ? deviating : nil)
        }
        return FuellingAssessment(
            enabled: enabled, reportedConcern: preferences.needsClinician, readings: readings,
            checkIns: checkInHistoryFailed ? [] : allCheckIns, hrv: hrv,
            performance: sessionsFailed
                ? .insufficientEvidence : performanceTrend(profile: profile, now: now, calendar: calendar),
            cycle: cycle, intentionalChangeUntil: profile?.intentionalWeightChangeUntil, on: day, calendar: calendar
        )
    }

    private func performanceTrend(
        profile: AthleteProfile?, now: Date, calendar: Calendar
    ) -> PerformanceTrend.Label {
        let sets = StrengthPerformance.recordedSets(in: record.sessions, through: now)
        let labels = record.exercises.map { exercise in
            let estimates = StrengthPerformance.estimatedOneRepMax(in: sets, exercise: exercise)
            let observations = estimates.map {
                PerformanceTrend.Observation(
                    sessionID: $0.set.sessionID.uuidString, date: $0.set.date, value: $0.weightKg,
                    comparisonKey: "\($0.set.exerciseID):\($0.set.source.rawValue):\($0.equationVersion)"
                )
            }
            return PerformanceTrend.strength(
                observations, context: .init(through: now, profile: profile, calendar: calendar)
            )
        }
        // Do not infer a general performance problem when comparable lifts disagree.
        let available = labels.filter { $0 != .insufficientEvidence }
        guard !available.isEmpty, !available.contains(.improving) else { return .insufficientEvidence }
        return available.contains(.declining) ? .declining : .withinVariability
    }
}
