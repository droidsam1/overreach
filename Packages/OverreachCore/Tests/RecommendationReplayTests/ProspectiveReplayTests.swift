import Domain
import Foundation
import Testing

@testable import RecommendationReplay

extension RecommendationReplayTests {
    private var policy: PolicyRevision { PolicyRevision(family: "private policy", revision: 2) }

    @Test func separatesWindowsSportsResponsesAndMissingFollowUp() throws {
        let session = StrengthSession(name: "Private name", startedAt: Date(timeIntervalSince1970: 1_767_484_800),
                                      endedAt: Date(timeIntervalSince1970: 1_767_488_400))
        let first = UUID()
        let input = ProspectiveInput(
            consent: true, start: "2026-01-01", stoppedOn: nil,
            decisions: [
                .init(id: first, policy: policy, sport: .strength, exposure: .block,
                      day: "2026-01-02", response: .accepted, recommendationID: nil),
                .init(id: UUID(), policy: policy, sport: .running, exposure: .session,
                      day: "2026-01-14", response: .declined, recommendationID: nil),
                .init(id: UUID(), policy: policy, sport: .strength, exposure: .deload,
                      day: "2026-01-15", response: .overridden, recommendationID: nil),
                .init(id: UUID(), policy: nil, sport: .running, exposure: .pairing,
                      day: "2026-01-28", response: .unobserved, recommendationID: nil),
                .init(id: UUID(), policy: policy, sport: .running, exposure: .session,
                      day: "2026-01-29", response: .accepted, recommendationID: nil),
            ],
            followUps: [
                .init(decisionID: first, policy: policy, measure: .strength, day: "2026-01-04",
                      sessionID: session.id.uuidString, comparable: true, change: .higher),
                .init(decisionID: first, policy: .init(family: "private policy", revision: 1),
                      measure: .strength, day: "2026-01-04", sessionID: session.id.uuidString, comparable: true),
            ]
        )
        let backup = BackupDocument(createdAt: Date(), sessions: [session])
        let counts = try ProspectiveCounts(input: input, backup: backup)
        #expect(counts.excluded == 1)
        #expect(counts.unmatchedFollowUps == 1)
        #expect(counts.groups.count == 4)
        let block = ProspectiveCounts.Group(policy: policy, sport: .strength, exposure: .block, window: 1)
        let deload = ProspectiveCounts.Group(policy: policy, sport: .strength, exposure: .deload, window: 2)
        #expect(counts.groups[block]?.changes[.strength]?[.higher] == 1)
        #expect(counts.groups[block]?.matched[.strength] == 1)
        #expect(counts.groups[.init(policy: policy, sport: .running, exposure: .session, window: 1)]?.unavailable == 1)
        #expect(counts.groups[deload]?.responses[.overridden] == 1)
        #expect(counts.groups[.init(policy: nil, sport: .running, exposure: .pairing, window: 2)]?.unknownPolicy == 1)
        for secret in [session.id.uuidString, first.uuidString, "Private name", "private policy", "2026-01"] {
            #expect(!counts.report.contains(secret))
        }
        let encoded = try JSONEncoder().encode(input)
        let data = try BackupCodec.encode(backup)
        let report = try ReplayCommand.report(arguments: ["b", "--prospective", "p"]) { $0 == "b" ? data : encoded }
        #expect(report.contains("## Next-set pilot"))
        #expect(report.contains(counts.report))
    }

    @Test func emptyLegacyStoppedAndInvalidInputs() throws {
        let backup = BackupDocument(createdAt: Date())
        var input = ProspectiveInput(consent: true, start: "2026-01-01", stoppedOn: "2026-01-15",
                                     decisions: [], followUps: [])
        let counts = try ProspectiveCounts(input: input, backup: backup)
        #expect(counts.stopped)
        #expect(counts.report.contains("No eligible decisions"))
        input.consent = false
        #expect(throws: ProspectiveCounts.Invalid.self) { try ProspectiveCounts(input: input, backup: backup) }
        input.consent = true
        input.start = "2026-02-30"
        #expect(throws: ProspectiveCounts.Invalid.self) { try ProspectiveCounts(input: input, backup: backup) }
    }

    @Test func rejectsUnmatchedNextSetAndLegacyRecords() throws {
        var legacy = BackupDocument(createdAt: Date(), sessions: [
            StrengthSession(name: "Private", startedAt: Date())
        ])
        legacy.formatVersion = 1
        let restored = try BackupCodec.decode(BackupCodec.encode(legacy))
        let input = ProspectiveInput(consent: true, start: "2026-01-01", stoppedOn: nil,
                                    decisions: [.init(id: UUID(), policy: policy, sport: .strength,
                                                      exposure: .nextSet, day: "2026-01-02",
                                                      response: .accepted, recommendationID: UUID())],
                                    followUps: [])
        let counts = try ProspectiveCounts(input: input, backup: restored)
        #expect(counts.excluded == 1)
        #expect(counts.groups.isEmpty)
    }
}
