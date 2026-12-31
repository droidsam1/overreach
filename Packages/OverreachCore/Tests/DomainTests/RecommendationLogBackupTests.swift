import Domain
import Foundation
import Testing

/// ADR-0073: logs in backups, the restore rules and the preferences.
@Suite("Recommendation logs in backups")
struct RecommendationLogBackupTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)

    private func log(policy: PolicyRevision?) -> RecommendationLog {
        RecommendationLog(automaticAtStart: true, records: [RecommendationRecord(
            shownAt: now, policy: policy, entryID: UUID(), sourceSetID: UUID(),
            base: .init(weightKg: 100, reps: 8, targetRPE: 7), proposed: nil,
            sets: [.init(setID: UUID(), mode: "future-mode", wasApplied: false, action: "future-action")]
        )])
    }

    private func session(_ log: RecommendationLog?, id: UUID = UUID()) -> StrengthSession {
        StrengthSession(id: id, name: "Push", startedAt: now, recommendationLog: log)
    }

    @Test func anUnknownPolicyAndUnknownValuesSurviveExport() throws {
        let document = BackupDocument(createdAt: now, sessions: [session(log(policy: nil))])
        let data = try BackupCodec.encode(document)
        #expect(String(data: data, encoding: .utf8)?.contains("\"policy\"") == false)
        #expect(try BackupCodec.decode(data) == document)
    }

    @Test func previousFormatsLoadWithoutLogsAndNewerOnesAreRefused() throws {
        let previous = Data("""
        {"formatVersion":10,"createdAt":0,"sessions":[{"id":"30000000-0000-0000-0000-000000000003",
        "name":"Push","startedAt":0,"entries":[],"source":"app"}],"profile":{}}
        """.utf8)
        let decoded = try BackupCodec.decode(previous)
        #expect(decoded.formatVersion == BackupDocument.currentFormatVersion)
        #expect(decoded.sessions.map(\.recommendationLog) == [nil])
        #expect(decoded.profile.recommendationRecording == nil)
        #expect(decoded.profile.recordsRecommendations && !decoded.profile.autoAdjustsNextSet)
        #expect(try BackupCodec.decode(Data(BackupFormatV1Tests.fixture.utf8))
            .sessions.allSatisfy { $0.recommendationLog == nil })

        let next = BackupDocument.currentFormatVersion + 1
        #expect(throws: BackupError.newerFormat(next)) {
            try BackupCodec.decode(Data(#"{"formatVersion":\#(next),"createdAt":0}"#.utf8))
        }
    }

    @Test func aCopyWithoutALogKeepsTheDeviceLogAndACopyWithOneWins() {
        let id = UUID()
        let device = log(policy: nil)
        let backup = log(policy: PolicyRevision(family: "strength.next-set-adjustment", revision: 1))
        let onDevice = [session(device, id: id)]
        #expect([session(nil, id: id)].keepingRecommendationLogs(from: onDevice).first?.recommendationLog == device)
        #expect([session(backup, id: id)].keepingRecommendationLogs(from: onDevice).first?.recommendationLog == backup)
        #expect([session(nil)].keepingRecommendationLogs(from: onDevice).first?.recommendationLog == nil)
    }

    @Test func aDeviceThatNeverChoseTakesTheBackupRecordingChoice() {
        var off = AthleteProfile()
        off.setRecordsRecommendations(false, at: now)
        #expect(AthleteProfile(sex: .female).inheritingRecommendationRecording(from: off)?
            .recordsRecommendations == false)
        var chosen = AthleteProfile()
        chosen.setRecordsRecommendations(true, at: now)
        #expect(chosen.inheritingRecommendationRecording(from: off) == nil)
        #expect(off.inheritingRecommendationRecording(from: chosen) == nil)
        #expect(AthleteProfile().inheritingRecommendationRecording(from: AthleteProfile()) == nil)
    }

    @Test func aLogIsKeptOnlyIfRecordingStayedOnSinceTheWorkoutStarted() {
        var profile = AthleteProfile()
        #expect(profile.keepsRecommendationLog(startedAt: now))
        profile.setRecordsRecommendations(false, at: now)
        #expect(!profile.keepsRecommendationLog(startedAt: now))
        profile.setRecordsRecommendations(true, at: now)
        #expect(!profile.keepsRecommendationLog(startedAt: now.addingTimeInterval(-1)))
        #expect(profile.keepsRecommendationLog(startedAt: now))
    }
}
