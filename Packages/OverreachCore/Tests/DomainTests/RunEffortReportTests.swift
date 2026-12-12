import Domain
import Foundation
import Testing

struct RunEffortReportTests {
    private let run = RunActivity(
        id: "original", source: .garmin, startedAt: Date(timeIntervalSince1970: 1_800_000_000),
        durationSeconds: 2_400, distanceMeters: 7_000
    )

    @Test func aSkipAndAReportedZeroAreDifferentAnswers() {
        #expect(RunEffortReport(run, skipped: true).validRPE == nil)
        #expect(RunEffortReport(run, sessionRPE: 0).validRPE == 0)
    }

    @Test(arguments: [-1.0, 10.1, Double.nan, Double.infinity])
    func invalidRatingsAreIgnored(_ rating: Double) {
        #expect(RunEffortReport(run, sessionRPE: rating).validRPE == nil)
    }

    @Test func aReportFromTheOtherSourceReplacesThePreviousAnswer() {
        let copy = RunActivity(
            id: "copy", source: .appleHealth, startedAt: run.startedAt.addingTimeInterval(10),
            durationSeconds: 2_400, distanceMeters: 7_000
        )
        let answer = RunEffortReport(copy, sessionRPE: 8.5)
        var profile = AthleteProfile()
        profile.record(RunEffortReport(run, skipped: true))
        profile.record(answer)
        #expect(profile.runEffortReports == [answer])
        #expect(answer.matches(run))
        #expect(profile.goal == nil)
    }

    @Test func anOlderProfileDecodesWithoutEffortReports() throws {
        let data = Data(#"{"goal":{"kind":"general","priorityLifts":[]}}"#.utf8)
        let profile = try JSONDecoder().decode(AthleteProfile.self, from: data)
        #expect(profile.runEffortReports.isEmpty)
        #expect(profile.goal?.kind == .general)
    }

    @Test func aRatingAndASkipRoundTripThroughTheBackupWithoutAGoal() throws {
        let secondRun = RunActivity(
            id: "second", source: .garmin, startedAt: run.startedAt.addingTimeInterval(86_400),
            durationSeconds: 1_800, distanceMeters: 5_000
        )
        let rating = RunEffortReport(run, sessionRPE: 7)
        let skip = RunEffortReport(secondRun, skipped: true)
        var profile = AthleteProfile()
        profile.record(rating)
        profile.record(skip)
        let backup = BackupDocument(createdAt: secondRun.startedAt, profile: profile)
        let restored = try BackupCodec.decode(BackupCodec.encode(backup))
        #expect(restored.profile.runEffortReports == [rating, skip])
        #expect(restored.profile.goal == nil)
    }

    @Test func protocolConfirmationIsOptionalAndOldReportsDecode() throws {
        let report = RunEffortReport(
            run, sessionRPE: 7, easyRunProtocol: "park loop", conditionsComparable: true,
            progressionComparable: true
        )
        let legacy = #"{"activityID":"old","source":"garmin","startedAt":0,"durationSeconds":1800,"sessionRPE":7}"#
        let decoded = try JSONDecoder().decode(RunEffortReport.self, from: Data(legacy.utf8))
        #expect(decoded.easyRunProtocol == nil)
        #expect(decoded.conditionsComparable == nil)
        #expect(decoded.progressionComparable == nil)
        let restored = try JSONDecoder().decode(RunEffortReport.self, from: JSONEncoder().encode(report))
        #expect(restored == report)
    }
}
