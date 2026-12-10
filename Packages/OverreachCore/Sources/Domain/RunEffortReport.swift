import Foundation

/// The athlete's CR-10 session effort for one recorded run, or a skipped effort prompt.
public struct RunEffortReport: Hashable, Codable, Sendable {
    public static let scale = 0.0...10.0

    public let activityID: String
    public let source: DataSourceKind
    public let startedAt: Date
    public let durationSeconds: Double
    public let sessionRPE: Double?
    public let skipped: Bool?

    public init(_ run: RunActivity, sessionRPE: Double? = nil, skipped: Bool? = nil) {
        activityID = run.id
        source = run.source
        startedAt = run.startedAt
        durationSeconds = run.durationSeconds
        self.sessionRPE = Self.validated(sessionRPE)
        self.skipped = skipped
    }

    /// Validates decoded values as well as newly entered answers.
    public var validRPE: Double? {
        guard skipped != true else { return nil }
        return Self.validated(sessionRPE)
    }

    private static func validated(_ rating: Double?) -> Double? {
        guard let rating, rating.isFinite, scale.contains(rating) else { return nil }
        return rating
    }

    /// The run identity as an activity, for reusing an existing report's identity.
    public var asActivity: RunActivity {
        RunActivity(id: activityID, source: source, startedAt: startedAt, durationSeconds: durationSeconds,
                    distanceMeters: 0)
    }

    /// One answer belongs to one run. Prefer its source identity, then the closest overlapping cross-source copy.
    public func matchingIndex(in runs: [RunActivity]) -> Int? {
        if let exact = runs.firstIndex(where: { $0.source == source && $0.id == activityID }) { return exact }
        return runs.indices.filter { matches(runs[$0]) }.min {
            abs(runs[$0].startedAt.timeIntervalSince(startedAt)) < abs(runs[$1].startedAt.timeIntervalSince(startedAt))
        }
    }

    public func matches(_ activity: RunActivity) -> Bool {
        RunPainReport(activityID: activityID, source: source, startedAt: startedAt,
                      durationSeconds: durationSeconds).matches(activity)
    }

    public func matches(_ other: RunEffortReport) -> Bool {
        matches(other.asActivity)
    }
}
