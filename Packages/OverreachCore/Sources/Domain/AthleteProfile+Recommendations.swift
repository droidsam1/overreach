import Foundation

/// The two next-set preferences (ADR-0073).
extension AthleteProfile {
    /// Absent means on.
    public var recordsRecommendations: Bool { recommendationRecording ?? true }
    /// Absent means off.
    public var autoAdjustsNextSet: Bool { automaticNextSetAdjustment ?? false }

    public mutating func setRecordsRecommendations(_ enabled: Bool, at now: Date) {
        if enabled && !recordsRecommendations { recommendationRecordingTurnedOnAt = now }
        recommendationRecording = enabled
    }

    /// A workout's log is kept only while recording is on and was not turned on after the workout started.
    public func keepsRecommendationLog(startedAt: Date) -> Bool {
        recordsRecommendations && recommendationRecordingTurnedOnAt.map { $0 <= startedAt } ?? true
    }

    /// The restore exception: a device that never chose a recording value takes the backup's, so a reinstall does
    /// not turn recording back on. `nil` when there is nothing to take.
    public func inheritingRecommendationRecording(from backup: AthleteProfile) -> AthleteProfile? {
        guard recommendationRecording == nil, backup.recommendationRecording != nil else { return nil }
        var profile = self
        profile.recommendationRecording = backup.recommendationRecording
        profile.recommendationRecordingTurnedOnAt = backup.recommendationRecordingTurnedOnAt
        return profile
    }
}
