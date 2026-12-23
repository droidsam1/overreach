import Domain
import TrainingServices

extension DailyAssessment {
    /// Do not present an unavailable symptom check-in as confirmed symptom absence.
    var availableReadiness: Readiness {
        guard checkInAvailability == .unavailable else { return readiness }
        return Readiness(level: .unknown, reasons: [.missingData])
    }
}
