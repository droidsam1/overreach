import Analytics
import Domain
import PresentationKit

extension RecoveryProgressModel {
    func performance(using inputs: PerformanceInputs) -> PerformanceProgress {
        var displayFormat = format
        if let profile = inputs.profile { displayFormat.weightUnit = profile.weightUnit }
        return PerformanceProgress(
            window: PerformanceComparison(through: inputs.today, days: performanceRange.days, calendar: calendar),
            format: displayFormat, symptomDays: inputs.symptomDays
        )
    }
}
