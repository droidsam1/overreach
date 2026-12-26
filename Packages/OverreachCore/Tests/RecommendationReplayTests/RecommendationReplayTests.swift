import Domain
import Foundation
import Testing

@testable import RecommendationReplay

private typealias Outcome = RecommendationRecord.SetOutcome

private let start = Date(timeIntervalSince1970: 1_700_000_000)
private let family = "strength.next-set-adjustment"
private let base = RecordedExerciseTarget.Set(weightKg: 97.5, reps: 8, targetRPE: 8)
private let lighter = RecordedExerciseTarget.Set(weightKg: 87.5, reps: 8, targetRPE: 8)
private let heavier = RecordedExerciseTarget.Set(weightKg: 100, reps: 8, targetRPE: 8)

private func set(_ weight: Double = 87.5, reps: Int? = 8, rpe: Double? = 8) -> WorkoutSet {
    WorkoutSet(weightKg: weight, reps: reps, rpe: rpe, completedAt: start)
}

private func record(
    revision: Int?, mode: String = Outcome.manual, action: String, wasApplied: Bool,
    proposed: RecordedExerciseTarget.Set? = lighter, sets: [WorkoutSet], kind: String = "nextSetAdjustment"
) -> RecommendationRecord {
    RecommendationRecord(
        kind: kind, shownAt: start, policy: revision.map { PolicyRevision(family: family, revision: $0) },
        entryID: UUID(), sourceSetID: UUID(), base: base, proposed: proposed,
        sets: sets.map { Outcome(setID: $0.id, mode: mode, wasApplied: wasApplied, action: action) }
    )
}

private func session(
    _ records: [RecommendationRecord]?, sets: [WorkoutSet] = [], automatic: Bool = false, version: Int = 1
) -> StrengthSession {
    var session = StrengthSession(
        name: "Secret session name", startedAt: start, endedAt: start.addingTimeInterval(3600),
        entries: [ExerciseEntry(exerciseID: UUID(), sets: sets, notes: "Secret note")], notes: "Secret note"
    )
    session.recommendationLog = records.map {
        RecommendationLog(version: version, automaticAtStart: automatic, records: $0)
    }
    return session
}

/// Two manual revision 1, one manual revision 2, one automatic revision 2 and one legacy exposure.
private func cohorts() -> [StrengthSession] {
    let followed = set(rpe: 10)
    let unrated = set(reps: 7, rpe: nil)
    let undone = set(97.5)
    let untouched = set(97.5)
    let legacy = set(97.5)
    return [
        session([
            record(revision: 1, action: Outcome.applied, wasApplied: true, sets: [followed]),
            record(revision: 1, action: Outcome.ignored, wasApplied: false, sets: [untouched]),
            record(revision: 2, action: Outcome.dismissed, wasApplied: true, sets: [undone]),
        ], sets: [followed, untouched, undone]),
        session([
            record(revision: 2, mode: Outcome.automatic, action: Outcome.applied, wasApplied: true, sets: [unrated]),
            record(revision: nil, action: Outcome.changed, wasApplied: false, sets: [legacy]),
        ], sets: [unrated, legacy], automatic: true),
    ]
}

private func group(
    _ revision: Int?, _ mode: PilotCounts.Mode, _ direction: PilotCounts.Direction? = .reduction
) -> PilotCounts.Group {
    let policy = revision.map { PolicyRevision(family: family, revision: $0) }
    return PilotCounts.Group(policy: .init(policy), mode: mode, direction: direction)
}

private func backup(_ sessions: [StrengthSession]) throws -> Data {
    try BackupCodec.encode(BackupDocument(createdAt: start, sessions: sessions))
}

private func report(_ sessions: [StrengthSession]) throws -> String {
    let data = try backup(sessions)
    return try ReplayCommand.report(arguments: ["backup.json"]) { _ in data }
}

@Suite struct RecommendationReplayTests {
    @Test func separatesPolicyAndModeCohortsWithTheirDenominators() throws {
        let counts = PilotCounts(sessions: try BackupCodec.decode(backup(cohorts())).sessions)

        #expect(counts.savedWorkouts == 2)
        #expect(counts.recordedWorkouts == 2)
        #expect(counts.startedAutomatic == 1)
        #expect(counts.groups.count == 4)
        #expect(counts.groups[group(1, .manual)]?.exposures == 2)
        #expect(counts.groups[group(1, .manual)]?.actions == [.applied: 1, .ignored: 1])
        #expect(counts.groups[group(2, .manual)]?.actions == [.dismissed: 1])
        #expect(counts.groups[group(2, .automatic)]?.actions == [.applied: 1])
        #expect(counts.groups[group(nil, .manual)]?.actions == [.changed: 1])
        #expect(counts.groups.values.reduce(0) { $0 + $1.exposures } == 5)
    }

    @Test func countsEffortRepsOverridesAndMissingRatings() {
        let counts = PilotCounts(sessions: cohorts())
        let total = counts.groups.values.reduce(PilotCounts.Tally(), +)

        #expect(total.appliedSets == 3)
        #expect(total.overridden == 1)
        #expect(total.followed == 2)
        #expect(total.rated == 1)
        #expect(total.withinBand == 0)
        #expect(total.exhausted == 1)
        #expect(total.withReps == 2)
        #expect(total.missedReps == 1)
        #expect(total.missingRating == 1)
    }

    @Test(arguments: [(7.0, 0), (7.5, 1), (9.0, 1), (9.5, 0)])
    func effortBandIsAboveTargetMinusOneUpToTargetPlusOne(rpe: Double, expected: Int) {
        let done = set(rpe: rpe)
        let log = [record(revision: 1, action: Outcome.applied, wasApplied: true, sets: [done])]
        let counts = PilotCounts(sessions: [session(log, sets: [done])])

        #expect(counts.groups[group(1, .manual)]?.withinBand == expected)
    }

    @Test func matchingSetsAreOneExposureAndDirectionsStayApart() {
        let applied = (0..<4).map { _ in set(100) }
        let ignored = set(97.5)
        let log = [
            record(revision: 1, action: Outcome.applied, wasApplied: true, proposed: heavier, sets: applied),
            record(revision: 1, action: Outcome.ignored, wasApplied: false, sets: [ignored]),
        ]
        let counts = PilotCounts(sessions: [session(log, sets: applied + [ignored])])

        #expect(counts.groups[group(1, .manual, .increase)]?.exposures == 1)
        #expect(counts.groups[group(1, .manual, .increase)]?.followed == 4)
        #expect(counts.groups[group(1, .manual)]?.exposures == 1)
    }

    @Test func leavesOutWithdrawnAdviceOtherKindsAndNewerLogs() {
        let done = set()
        let log = [
            record(revision: 1, action: Outcome.withdrawn, wasApplied: true, sets: [done]),
            record(revision: 1, action: Outcome.ignored, wasApplied: false, proposed: nil, sets: [done]),
            record(revision: 1, action: Outcome.ignored, wasApplied: false, sets: [done], kind: "Secret kind"),
        ]
        let newer = session(
            [record(revision: 1, action: Outcome.applied, wasApplied: true, sets: [done])], version: 2
        )
        let counts = PilotCounts(sessions: [session(log, sets: [done]), newer])

        #expect(counts.withdrawnSets == 1)
        #expect(counts.otherKindRecords == 1)
        #expect(counts.unsupportedLogs == 1)
        #expect(counts.recordedWorkouts == 1)
        #expect(counts.groups.count == 1)
        #expect(counts.groups[group(1, .manual, nil)]?.exposures == 1)
        #expect(counts.groups[group(1, .manual, nil)]?.actions == [:])
    }

    @Test func reportLabelsPooledRowsAndHoldsNoIdentifiers() throws {
        let sessions = cohorts()
        let text = try report(sessions)

        #expect(text.contains("| next-set r1 | manual | reduction | 2 | 1/2 | 0/2 | 0/2 | 1/2 | 0/2 |"))
        #expect(text.contains("| next-set r2 | automatic | reduction | 0/1 | 1/1 | 0/0 | 0/0 | 1/1 | 1/1 |"))
        #expect(text.contains("| pooled: all policies | pooled: all modes | pooled: both | 5 |"))
        let records = sessions.compactMap(\.recommendationLog).flatMap(\.records)
        let ids = sessions.map(\.id) + records.flatMap { [$0.id, $0.entryID, $0.sourceSetID] + $0.sets.map(\.setID) }
        for secret in ids.map(\.uuidString) + ["Secret", "97.5", "87.5", "2023"] {
            #expect(!text.contains(secret))
        }
    }

    @Test func readsAnEmptyBackupAndOneFromBeforeOutcomes() throws {
        let empty = try report([])
        #expect(empty.contains("Recorded workouts: 0/0"))
        #expect(empty.contains("No suggestions with a new target are recorded."))

        var old = BackupDocument(createdAt: start, sessions: [session(nil, sets: [set()])])
        old.formatVersion = 1
        let data = try BackupCodec.encode(old)
        let text = try ReplayCommand.report(arguments: ["old.json"]) { _ in data }
        #expect(text.contains("Recorded workouts: 0/1"))
    }

    @Test func addsTheOtherReplayOutputsAsSaved() throws {
        let muscle = "rule,participants_flagged,participants_assessed,weeks_flagged,weeks_assessed\r\n"
            + "\(MuscleBalanceFinding.Rule.allCases[0].rawValue),1,1,2,6\r\n"
        let circadian = "window,nights,sessions,sri,midpoint_sd_min,weekend_shift_min,training_sd_min,"
            + "effort_assessed,hard,near_bed,irregular_sleep,midpoint_fallback,"
            + "weekend_shift,variable_training,late_hard\n1,20,8,-12.50,,-45.00,,6,2,,0,,0,,\n"
        let files = [
            "b": try backup([]),
            // Windows PowerShell redirection.
            "m": try #require(muscle.data(using: .utf16)),
            "c": Data(circadian.utf8),
        ]
        let text = try ReplayCommand.report(arguments: ["b", "--circadian", "c", "--muscle-balance", "m"]) {
            try #require(files[$0])
        }

        #expect(text.contains("## Muscle-balance replay"))
        #expect(text.contains(",1,1,2,6\n```"))
        #expect(text.contains("## Circadian replay"))
        #expect(text.contains("1,20,8,-12.50,,-45.00,,6,2,,0,,0,,\n```"))
    }

    @Test(arguments: [
        "[{\"start\":\"2026-01-01T23:00:00Z\"}]",
        "rule,participants_flagged,participants_assessed,weeks_flagged,weeks_assessed\nSecret,1,1,1,1",
    ])
    func refusesAFileThatIsNotAReplayOutput(content: String) throws {
        let data = try backup([])
        #expect(throws: ReplayCommand.Failure.self) {
            try ReplayCommand.report(arguments: ["b", "--muscle-balance", "m"]) {
                $0 == "b" ? data : Data(content.utf8)
            }
        }
    }

    @Test(arguments: [[], ["a", "b"], ["a", "--circadian"], ["--unknown", "a"]])
    func rejectsOtherArguments(arguments: [String]) {
        #expect(throws: ReplayCommand.Failure(message: ReplayCommand.usage, status: 2)) {
            try ReplayCommand.report(arguments: arguments) { _ in Data() }
        }
    }
}
