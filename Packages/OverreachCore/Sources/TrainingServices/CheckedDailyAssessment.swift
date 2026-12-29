import Domain
import Foundation
import Analytics

/// Reject non-finite recovery readings before numerical rules consume them.
public enum CheckedDailyAssessment {
    public enum Failure: Error { case nonFiniteRecovery }

    public static func assess(
        _ snapshot: TrainingRecordLoader.Snapshot, profile: AthleteProfile?, now: Date,
        settings: ReadinessRules.Settings, calendar: Calendar
    ) throws -> DailyAssessment {
        for day in snapshot.record.metrics {
            let readings = [day.hrvRMSSDMs, day.hrvSDNNMs, day.restingHeartRate, day.sleepSeconds]
            guard readings.compactMap({ $0 }).allSatisfy(\.isFinite) else {
                throw Failure.nonFiniteRecovery
            }
        }
        return snapshot.assessment(profile: profile, now: now, settings: settings, calendar: calendar)
    }
}
