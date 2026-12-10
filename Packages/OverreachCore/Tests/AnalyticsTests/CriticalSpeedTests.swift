@testable import Analytics
import Domain
import Foundation
import Testing

@Suite("Critical speed from training")
struct CriticalSpeedTests {
    private func effort(seconds: Double, meters: Double) -> RunningBestEfforts.Effort {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let run = RunActivity(
            id: "run", source: .garmin, startedAt: start, durationSeconds: seconds, distanceMeters: meters
        )
        return .init(span: .seconds(seconds), distanceMeters: meters, seconds: seconds, start: start,
                     run: run, basis: .track)
    }

    private func curve(
        _ durations: [Double], speed: Double = 4, intercept: Double = 180, scale: Double = 1
    ) -> [RunningBestEfforts.Effort] {
        durations.map { effort(seconds: $0, meters: (intercept + speed * $0) * scale) }
    }

    @Test func recoversKnownCriticalSpeed() throws {
        let estimate = try #require(CriticalSpeed.estimate(from: curve([1_800, 360, 180, 720])))
        #expect(abs(estimate.paceSecondsPerKm / 250 - 1) < 0.02)
    }

    @Test func positiveFivePercentDistanceBiasStaysInsideSlowSideRange() throws {
        let estimate = try #require(CriticalSpeed.estimate(from: curve([180, 480, 1_800], scale: 1.05)))
        #expect(estimate.paceRangeSecondsPerKm.contains(250))
        #expect(estimate.paceRangeSecondsPerKm.lowerBound == estimate.paceSecondsPerKm)
        #expect(estimate.paceRangeSecondsPerKm.upperBound > estimate.paceSecondsPerKm)
    }

    @Test func fitsAllEligiblePointsWithMixedDistanceNoise() throws {
        // Distances on the same 4 m/s line with -5%, +5% and +2% perturbations, respectively.
        let noisy = [
            effort(seconds: 180, meters: 855), effort(seconds: 480, meters: 2_205),
            effort(seconds: 1_800, meters: 7_527.6),
        ]
        let estimate = try #require(CriticalSpeed.estimate(from: noisy))
        #expect(abs(estimate.paceSecondsPerKm - 244.34) < 0.1)
        #expect(estimate.paceRangeSecondsPerKm.contains(250))
    }

    @Test(arguments: [[179.0, 360], [720.0, 1_801], [300.0, 599], [360.0, 360], [720.0], []])
    func requiresTwoEligibleDurationsSpanningAFactorOfTwo(durations: [Double]) {
        #expect(CriticalSpeed.estimate(from: curve(durations)) == nil)
    }

    @Test func includesBothDurationBoundariesAndAnExactFactorOfTwo() {
        #expect(CriticalSpeed.estimate(from: curve([180, 360])) != nil)
        #expect(CriticalSpeed.estimate(from: curve([900, 1_800])) != nil)
    }

    @Test func ignoresOutOfWindowAndInvalidEffortsAndKeepsFarthestAtEachDuration() throws {
        let eligible = curve([180, 360, 480])
        let other = [
            effort(seconds: 179, meters: 1_000), effort(seconds: 1_801, meters: 10_000),
            effort(seconds: 360, meters: 1_500), effort(seconds: 720, meters: .infinity),
        ]
        let expected = try #require(CriticalSpeed.estimate(from: eligible))
        #expect(CriticalSpeed.estimate(from: other + eligible) == expected)
    }

    @Test func rejectsImplausibleInterceptOrSpeed() {
        #expect(CriticalSpeed.estimate(from: curve([180, 720], intercept: -40)) == nil)
        #expect(CriticalSpeed.estimate(from: curve([180, 720], intercept: 450)) == nil)
        #expect(CriticalSpeed.estimate(from: curve([180, 720], speed: 1.3, intercept: 160)) == nil)
        let decliningDistance = [effort(seconds: 180, meters: 900), effort(seconds: 360, meters: 800)]
        #expect(CriticalSpeed.estimate(from: decliningDistance) == nil)
    }

    @Test func thirtyMinuteHeuristicAgreesWithThresholdAndEasyPaceChecks() throws {
        let estimate = try #require(CriticalSpeed.estimate(from: curve([180, 720])))
        let targets = estimate.targets()
        let threshold = try #require(targets.first { $0.zone == .threshold })
        let hourPace = (threshold.paceSecondsPerKm.lowerBound + threshold.paceSecondsPerKm.upperBound) / 2
        #expect(abs(hourPace / estimate.paceSecondsPerKm - 1.04) < 0.005)

        let easy = try #require(targets.first { $0.zone == .easy })
        let hunterEasyCeiling = estimate.paceSecondsPerKm / 0.82
        #expect(abs(easy.paceSecondsPerKm.lowerBound / hunterEasyCeiling - 1) < 0.03)
    }
}
