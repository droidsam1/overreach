import Domain
import Foundation
import Testing

@Suite("Running goal: continuous running")
struct RunningGoalContinuityTests {
    private let start = Date(timeIntervalSince1970: 1_790_000_000)

    private func completion(
        distance: Double, longestRun: Double?, painFree: Bool = true
    ) -> PlannedRunCompletion {
        let running = longestRun.map {
            RunWalkSplits.Part(distanceMeters: $0, durationSeconds: $0 * 0.4, segments: 1, longestSegmentMeters: $0)
        }
        let activity = RunActivity(id: "watch", source: .garmin, startedAt: start, durationSeconds: 1_800,
                                   distanceMeters: distance, runWalk: running.map { RunWalkSplits(running: $0) })
        var result = PlannedRunCompletion(activity)
        result.painDuring = !painFree
        result.painAfter = !painFree
        return result
    }

    private let continuous = RunningGoal(distanceMeters: 5_000, aimsForPainFree: true,
                                         requiresContinuousRunning: true)
    private let anyRun = RunningGoal(distanceMeters: 5_000, aimsForPainFree: true)

    @Test func walkBreaksDoNotMeetAContinuousGoalButMeetAPlainOne() {
        let result = completion(distance: 5_020, longestRun: 2_000)
        #expect(!continuous.isMet(by: result))
        #expect(continuous.outcome(of: result) == .notMet)
        #expect(anyRun.isMet(by: result))
    }

    @Test func noRunWalkDataIsUnknownNeverAchieved() {
        let result = completion(distance: 5_000, longestRun: nil)
        #expect(result.longestContinuousRunMeters == nil)
        #expect(!continuous.isMet(by: result))
        #expect(continuous.outcome(of: result) == .unknownContinuity)
        #expect(anyRun.isMet(by: result))
    }

    @Test func aFullyContinuousRunMeetsIt() {
        let result = completion(distance: 5_020, longestRun: 5_010)
        #expect(continuous.isMet(by: result))
        #expect(continuous.outcome(of: result) == .met)
    }

    @Test func otherCriteriaStillApplyBeforeContinuity() {
        #expect(continuous.outcome(of: completion(distance: 5_020, longestRun: 5_020, painFree: false)) == .notMet)
        #expect(continuous.outcome(of: completion(distance: 4_900, longestRun: nil)) == .notMet)
    }

    @Test func aNonPositiveLongestSegmentIsUnknown() {
        #expect(completion(distance: 5_000, longestRun: 0).longestContinuousRunMeters == nil)
    }

    @Test func storedDataWithoutTheNewKeysDecodesAndStaysUnchanged() throws {
        let goal = try JSONDecoder().decode(
            RunningGoal.self, from: Data(#"{"distanceMeters":5000,"aimsForPainFree":true}"#.utf8))
        #expect(goal == anyRun)
        let encoded = try String(data: JSONEncoder().encode(anyRun), encoding: .utf8) ?? ""
        #expect(!encoded.contains("requiresContinuousRunning"))
        let round = try JSONDecoder().decode(RunningGoal.self, from: JSONEncoder().encode(continuous))
        #expect(round == continuous)

        let plain = completion(distance: 5_000, longestRun: nil)
        let data = try JSONEncoder().encode(plain)
        #expect(!(String(data: data, encoding: .utf8) ?? "").contains("longestContinuousRunMeters"))
        #expect(try JSONDecoder().decode(PlannedRunCompletion.self, from: data).longestContinuousRunMeters == nil)
        let measured = completion(distance: 5_000, longestRun: 3_000)
        #expect(try JSONDecoder().decode(PlannedRunCompletion.self, from: JSONEncoder().encode(measured))
            .longestContinuousRunMeters == 3_000)
    }
}
