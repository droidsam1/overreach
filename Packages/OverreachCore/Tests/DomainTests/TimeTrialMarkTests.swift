import Domain
import Foundation
import Testing

@Suite("Time-trial mark storage")
struct TimeTrialMarkTests {
    private let start = Date(timeIntervalSince1970: 1_790_000_000)

    @Test func theMarkOnARunAndInTheProfileRoundTripThroughABackup() throws {
        let marked = RunActivity(id: "g1", source: .garmin, startedAt: start, durationSeconds: 720,
                                 distanceMeters: 3_000, isTimeTrial: true)
        let other = RunActivity(id: "g2", source: .garmin, startedAt: start.addingTimeInterval(86_400),
                                durationSeconds: 1_800, distanceMeters: 5_000)
        var profile = AthleteProfile()
        profile.timeTrialRuns = [RunMark(marked)]
        let document = BackupDocument(createdAt: start, profile: profile, garmin: GarminBackup(runs: [marked, other]))
        let decoded = try BackupCodec.decode(BackupCodec.encode(document))
        #expect(decoded == document)
        #expect(decoded.garmin?.runs.map(\.isTimeTrial) == [true, nil])
        #expect(decoded.profile.timeTrialRuns == [RunMark(marked)])
    }

    @Test func olderBackupsWithoutTheMarkStillLoad() throws {
        let run = #"{"id": "g1", "source": "garmin", "startedAt": 0, "durationSeconds": 720, "distanceMeters": 3000}"#
        let garmin = #"{"metrics": [], "runs": [\#(run)], "strength": [], "walks": []}"#
        let profile = #"{"cycleTracking": "off"}"#
        let old = Data(#"{"formatVersion": 1, "createdAt": 0, "profile": \#(profile), "garmin": \#(garmin)}"#.utf8)
        let decoded = try BackupCodec.decode(old)
        #expect(decoded.profile.timeTrialRuns == nil)
        #expect(decoded.garmin?.runs.first?.isTimeTrial == nil)
    }
}
