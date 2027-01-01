import Domain
import Foundation
import Testing

@testable import RecommendationReplay

extension RecommendationReplayTests {
    var policy: PolicyRevision { PolicyRevision(family: "private policy", revision: 2) }

    func strengthSession(_ start: Date, exercise: UUID, reps: Int, rpe: Double) -> StrengthSession {
        let set = WorkoutSet(weightKg: 50, reps: reps, rpe: rpe, completedAt: start.addingTimeInterval(60))
        var target = RecordedExerciseTarget(sets: [.init(weightKg: 50, reps: 5, targetRPE: 8)],
                                            unavailableSetIndices: [])
        target.performedSetIDs = [0: set.id]
        let entry = ExerciseEntry(exerciseID: exercise, sets: [set], recordedStrengthTarget: target)
        return StrengthSession(name: "Private", startedAt: start, endedAt: start.addingTimeInterval(3600),
                               entries: [entry])
    }

    @Test func rejectsAmbiguousExercisesAndPartners() {
        let start = Date(timeIntervalSince1970: 1_767_312_000)
        let firstExercise = UUID()
        let secondExercise = UUID()
        var baseline = strengthSession(start, exercise: firstExercise, reps: 5, rpe: 8)
        var next = strengthSession(start.addingTimeInterval(86_400), exercise: firstExercise, reps: 6, rpe: 7)
        baseline.entries += strengthSession(start, exercise: secondExercise, reps: 5, rpe: 8).entries
        next.entries += strengthSession(start, exercise: secondExercise, reps: 6, rpe: 7).entries
        baseline.entries[0].sets[0].rpe = nil
        baseline.entries[1].sets[0].reps = nil
        let context = ProspectiveInput.Context(comparisonID: UUID(), baselineSessionID: baseline.id.uuidString,
            nextSessionID: next.id.uuidString, confirmed: true)
        let sources = ProspectiveCounts.Sources(BackupDocument(createdAt: start, sessions: [baseline, next]))
        #expect(sources.performanceChange(context, measure: .strength, recordID: nil) == nil)
        #expect(sources.performanceChange(context, measure: .strengthRPE, recordID: nil) == nil)
        #expect(sources.uniquePartner(baseline.id.uuidString, sport: .strength, before: next.startedAt) != nil)
        #expect(sources.uniquePartner(baseline.id.uuidString, sport: .strength, before: start) == nil)
        #expect(sources.uniquePartner(baseline.id.uuidString, sport: .strength,
                                      before: start.addingTimeInterval(4 * 86_400)) == nil)
        #expect(sources.hasActivity(.strength, from: start.addingTimeInterval(1800),
                                    through: start.addingTimeInterval(7200)))
        var extra = baseline
        extra.entries.removeLast()
        extra.entries[0].sets.insert(WorkoutSet(weightKg: 50, reps: 4), at: 0)
        let unlinked = ProspectiveCounts.Sources(BackupDocument(createdAt: start, sessions: [extra, next]))
        #expect(unlinked.performanceChange(context, measure: .strength, recordID: nil) == nil)
    }

    @Test func ordersNextSetFollowUpWithinTheSameDay() throws {
        let day = Date(timeIntervalSince1970: 1_767_312_000)
        let exercise = UUID()
        var baseline = strengthSession(day.addingTimeInterval(7 * 3600), exercise: exercise, reps: 5, rpe: 8)
        var next = strengthSession(day.addingTimeInterval(19 * 3600), exercise: exercise, reps: 6, rpe: 7)
        let entry = baseline.entries[0]
        let record = RecommendationRecord(shownAt: day.addingTimeInterval(8 * 3600), policy: policy,
            entryID: entry.id, sourceSetID: entry.sets[0].id,
            base: .init(weightKg: 50, reps: 5, targetRPE: 8),
            proposed: .init(weightKg: 50, reps: 6, targetRPE: 8),
            sets: [.init(setID: entry.sets[0].id, mode: "manual", wasApplied: true,
                         action: RecommendationRecord.SetOutcome.applied)])
        baseline.recommendationLog = .init(automaticAtStart: false, records: [record])
        let id = UUID()
        var context = ProspectiveInput.Context(comparisonID: UUID(), baselineSessionID: baseline.id.uuidString,
            nextSessionID: next.id.uuidString, confirmed: true, decisionID: id,
            evidenceSessionID: next.id.uuidString, evidenceTime: next.startedAt)
        var input = ProspectiveInput(consent: true, start: "2026-01-01", stoppedOn: nil,
            decisions: [.init(id: id, policy: policy, sport: .strength, exposure: .nextSet,
                              day: "2026-01-02", response: .accepted, recommendationID: record.id)],
            followUps: [.init(decisionID: id, policy: policy, measure: .strength, day: "2026-01-02",
                              sessionID: next.id.uuidString, comparable: true, context: context)])
        let backup = BackupDocument(createdAt: day, sessions: [baseline, next])
        #expect(try ProspectiveCounts(input: input, backup: backup).unmatchedFollowUps == 0)
        var timed = input
        timed.decisions[0].exposure = .session
        timed.decisions[0].recommendationID = nil
        timed.decisions[0].shownAt = day.addingTimeInterval(8 * 3600)
        #expect(try ProspectiveCounts(input: timed, backup: backup).unmatchedFollowUps == 0)
        timed.decisions[0].shownAt = day.addingTimeInterval(20 * 3600)
        #expect(try ProspectiveCounts(input: timed, backup: backup).unmatchedFollowUps == 1)
        next.startedAt = day.addingTimeInterval(7.5 * 3600)
        context.evidenceTime = next.startedAt
        input.followUps[0].context = context
        let reversed = BackupDocument(createdAt: day, sessions: [baseline, next])
        #expect(try ProspectiveCounts(input: input, backup: reversed).unmatchedFollowUps == 1)
    }

    @Test func separatesNextSetComparisonsForDifferentExercises() throws {
        let day = Date(timeIntervalSince1970: 1_767_225_600)
        let exercises = [UUID(), UUID()]
        var baseline = strengthSession(day, exercise: exercises[0], reps: 5, rpe: 8)
        baseline.entries += strengthSession(day, exercise: exercises[1], reps: 5, rpe: 8).entries
        var next = strengthSession(day.addingTimeInterval(86_400), exercise: exercises[0], reps: 6, rpe: 7)
        next.entries += strengthSession(next.startedAt, exercise: exercises[1], reps: 6, rpe: 7).entries
        for index in baseline.entries.indices {
            baseline.entries[index].sets[0].completedAt = day.addingTimeInterval(180)
        }
        let records = baseline.entries.map { entry in
            RecommendationRecord(shownAt: day.addingTimeInterval(120), policy: policy,
                entryID: entry.id, sourceSetID: entry.sets[0].id,
                base: .init(weightKg: 50, reps: 5, targetRPE: 8),
                proposed: .init(weightKg: 50, reps: 6, targetRPE: 8),
                sets: [.init(setID: entry.sets[0].id, mode: "manual", wasApplied: true,
                             action: RecommendationRecord.SetOutcome.applied)])
        }
        baseline.recommendationLog = .init(automaticAtStart: false, records: records)
        let decisions = records.map { record in
            ProspectiveInput.Decision(id: UUID(), policy: policy, sport: .strength, exposure: .nextSet,
                day: "2026-01-01", response: .accepted, recommendationID: record.id)
        }
        let follow = decisions.map { decision in
            let context = ProspectiveInput.Context(comparisonID: UUID(), baselineSessionID: baseline.id.uuidString,
                nextSessionID: next.id.uuidString, confirmed: true, decisionID: decision.id,
                evidenceSessionID: next.id.uuidString, evidenceTime: next.startedAt)
            return ProspectiveInput.FollowUp(decisionID: decision.id, policy: policy, measure: .strength,
                day: "2026-01-02", sessionID: next.id.uuidString, comparable: true, context: context)
        }
        let backup = BackupDocument(createdAt: day, sessions: [baseline, next])
        for ordered in [follow, Array(follow.reversed())] {
            let input = ProspectiveInput(consent: true, start: "2026-01-01", stoppedOn: nil,
                decisions: decisions, followUps: ordered)
            #expect(try ProspectiveCounts(input: input, backup: backup).unmatchedFollowUps == 0)
        }
        try checkCutoff(day: day, baseline: baseline, decisions: decisions, follow: follow, backup: backup)
    }

    private func checkCutoff(
        day: Date, baseline: StrengthSession, decisions: [ProspectiveInput.Decision],
        follow: [ProspectiveInput.FollowUp], backup: BackupDocument
    ) throws {
        var late = follow[0]
        late.day = "2026-01-03"
        var stopped = ProspectiveInput(consent: true, start: "2026-01-01", stoppedOn: "2026-01-03",
            decisions: decisions, followUps: follow + [late])
        let next = backup.sessions[1]
        var crossing = next
        crossing.endedAt = day.addingTimeInterval(2 * 86_400 + 60)
        let crossingBackup = BackupDocument(createdAt: day, sessions: [baseline, crossing])
        let crossingCounts = try ProspectiveCounts(input: stopped, backup: crossingBackup)
        #expect(crossingCounts.groups.values.reduce(0) { $0 + ($1.matched[.strength] ?? 0) } == 0)
        let counts = try ProspectiveCounts(input: stopped, backup: backup)
        #expect(counts.unmatchedFollowUps == 1)
        #expect(counts.groups.values.reduce(0) { $0 + ($1.matched[.strength] ?? 0) } == 2)
        var baseline = baseline
        baseline.entries[0].sets[0].completedAt = day.addingTimeInterval(60)
        let beforeOffer = BackupDocument(createdAt: day, sessions: [baseline, next])
        let preOffer = try ProspectiveCounts(input: stopped, backup: beforeOffer)
        #expect(preOffer.groups.values.reduce(0) { $0 + $1.linkedWork } == 1)
        baseline.entries[0].sets[0].completedAt = day.addingTimeInterval(2 * 86_400)
        stopped.followUps = []
        let lateWork = BackupDocument(createdAt: day, sessions: [baseline, next])
        let work = try ProspectiveCounts(input: stopped, backup: lateWork)
        #expect(work.groups.values.reduce(0) { $0 + $1.linkedWork } == 1)
    }

    @Test func rejectsUnverifiedCompetingRun() {
        let start = Date(timeIntervalSince1970: 1_767_225_600)
        var run = RunActivity(id: "first", source: .garmin, startedAt: start, durationSeconds: 1800,
                              distanceMeters: 5000)
        run.elapsedSeconds = 2000
        var other = RunActivity(id: "other", source: .garmin, startedAt: start.addingTimeInterval(3600),
                                durationSeconds: 1800, distanceMeters: 5000)
        let next = start.addingTimeInterval(7200)
        let backup = BackupDocument(createdAt: start, sessions: [], garmin: .init(runs: [run]))
        let known = ProspectiveCounts.Sources(backup)
        #expect(known.uniquePartner("first", sport: .running, before: next) != nil)
        other.elapsedSeconds = nil
        let ambiguous = ProspectiveCounts.Sources(BackupDocument(createdAt: start, sessions: [],
            garmin: .init(runs: [run, other])))
        #expect(ambiguous.uniquePartner("first", sport: .running, before: next) == nil)
    }
}
