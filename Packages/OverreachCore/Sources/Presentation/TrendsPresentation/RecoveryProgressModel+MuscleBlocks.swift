import Domain
import Foundation
import PresentationKit

extension RecoveryProgressModel {
    public var powerliftingWeightUnitLabel: String { powerliftingWeightUnit.symbol }
    var powerliftingWeightUnit: WeightUnit {
        performanceInputs?.profile?.weightUnit ?? format.weightUnit
    }

    public func muscleBlockReferences(for option: StrengthPerformanceOption) -> [MuscleBlockReference] {
        MuscleBlockPresentation.references(option.sets, format: muscleBlockFormat)
    }

    public func muscleBlockComparison(_ request: MuscleBlockRequest) -> MuscleBlockReading {
        guard let inputs = performanceInputs, inputs.sessionsAvailable else { return .unavailable(.incompleteCoverage) }
        return MuscleBlockPresentation.read(
            request, records: .init(sessions: inputs.sessions, exercises: inputs.exercises, runs: inputs.runs),
            now: inputs.now,
            calendar: calendar, format: muscleBlockFormat
        )
    }

    private var muscleBlockFormat: Format {
        var result = format
        result.weightUnit = powerliftingWeightUnit
        return result
    }

    public func muscleBlockRunningDistance(_ text: String) -> Double? {
        guard let value = parsedNumber(text), value.isFinite, value >= 0 else { return nil }
        return value
    }

    public var muscleBlockDefaultDates: (first: Date, second: Date) {
        MuscleBlockPresentation.defaultDates(now: performanceInputs?.now ?? .now, calendar: calendar)
    }
}
