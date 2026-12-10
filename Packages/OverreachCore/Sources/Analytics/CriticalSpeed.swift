import Domain

/// Fits distance against time on the best-effort curve (ADR-0062).
public enum CriticalSpeed {
    public static let evidence = EvidenceReference(key: "running-critical-speed", level: .limited)

    public struct Estimate: Sendable, Equatable {
        /// Fitted pace at the fast end, in seconds per kilometre.
        public var paceSecondsPerKm: Double { paceRangeSecondsPerKm.lowerBound }

        /// A one-sided pacing allowance for noisy training data.
        public let paceRangeSecondsPerKm: ClosedRange<Double>

        /// Treating critical speed as a 30-minute performance is a heuristic (ADR-0062).
        public func targets(settings: RunningIntensity.Settings = .init()) -> [RunningIntensity.Target] {
            RunningIntensity.targets(
                distanceMeters: equivalentDistanceMeters, seconds: Self.equivalentSeconds, goal: nil, settings: settings
            )
        }

        static let equivalentSeconds = 30.0 * 60
        var equivalentDistanceMeters: Double { Self.equivalentSeconds / paceSecondsPerKm * 1_000 }
    }

    /// Requires at least two eligible durations spanning a factor of two. At equal durations, keep the farthest.
    public static func estimate(from curve: [RunningBestEfforts.Effort]) -> Estimate? {
        let plausiblePace = RunningBestEfforts.Settings().plausiblePaceSecondsPerKm
        var distanceByDuration: [Double: Double] = [:]
        for effort in curve where (180...1_800).contains(effort.seconds) {
            let distance = effort.distanceMeters
            guard distance.isFinite, distance > 0, plausiblePace.contains(effort.paceSecondsPerKm) else { continue }
            distanceByDuration[effort.seconds] = max(distance, distanceByDuration[effort.seconds, default: 0])
        }
        let points = distanceByDuration.sorted { $0.key < $1.key }
        guard let shortest = points.first?.key, let longest = points.last?.key, longest >= 2 * shortest else {
            return nil
        }

        let count = Double(points.count)
        let meanTime = points.reduce(0.0) { $0 + $1.key } / count
        let meanDistance = points.reduce(0.0) { $0 + $1.value } / count
        var covariance = 0.0
        var variance = 0.0
        for (time, distance) in points {
            let timeOffset = time - meanTime
            covariance += timeOffset * (distance - meanDistance)
            variance += timeOffset * timeOffset
        }
        let speed = covariance / variance
        let intercept = meanDistance - speed * meanTime
        let pace = 1_000 / speed
        // Allow sub-millimetre rounding at zero. The 400 m cap is a plausibility heuristic.
        guard plausiblePace.contains(pace), (-0.000_001...400).contains(intercept) else { return nil }

        // A 5% reduction in fitted speed widens the pace range only towards slower paces.
        return Estimate(paceRangeSecondsPerKm: pace...(pace / 0.95))
    }
}
