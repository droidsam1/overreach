@testable import Analytics
import Domain
import Foundation
import Testing

@Suite("Session review")
struct SessionReviewTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let bench = Exercise(name: "Bench Press", primaryMuscles: [.chest], secondaryMuscles: [.triceps],
                                 equipment: .barbell)

    private func session(daysAgo: Double, weight: Double, reps: [Int], name: String = "Push") -> StrengthSession {
        StrengthSession(
            name: name, startedAt: now.addingTimeInterval(-daysAgo * 86_400),
            endedAt: now.addingTimeInterval(-daysAgo * 86_400 + 3_000),
            entries: [ExerciseEntry(exerciseID: bench.id, sets: reps.map { WorkoutSet(weightKg: weight, reps: $0, rpe: 8) })]
        )
    }

    private func target(_ weight: Double, _ reps: [Int]) -> ExerciseTarget {
        ExerciseTarget(sets: reps.map { PlannedSet(weightKg: weight, reps: $0, targetRPE: 8) }, reasons: [])
    }

    private func review(_ today: StrengthSession, target: ExerciseTarget?, history: [StrengthSession]) -> SessionReview {
        SessionReviewer.review(today, targets: target.map { [bench.id: $0] } ?? [:], history: history,
                               exercises: [bench], settings: [:])
    }

    @Test func outcomesCompareWithTheTarget() {
        let history = [session(daysAgo: 3, weight: 60, reps: [9, 9, 9])]
        let plan = target(60, [10, 10, 10])
        #expect(review(session(daysAgo: 0, weight: 60, reps: [11, 10, 10]), target: plan, history: history)
            .exercises.first?.outcome == .exceeded)
        #expect(review(session(daysAgo: 0, weight: 60, reps: [10, 10, 10]), target: plan, history: history)
            .exercises.first?.outcome == .met)
        #expect(review(session(daysAgo: 0, weight: 60, reps: [10, 9, 8]), target: plan, history: history)
            .exercises.first?.outcome == .below(repsShort: 2))
        var partial = session(daysAgo: 0, weight: 60, reps: [10])
        partial.entries[0].countsForProgression = false
        #expect(review(partial, target: plan, history: history).exercises.first?.outcome == .unfinished)
        #expect(review(session(daysAgo: 0, weight: 60, reps: [10]), target: nil, history: [])
            .exercises.first?.outcome == .noTarget)
    }

    @Test(arguments: [false, true])
    func reducedAndCappedSessionsUseRecordedTargets(capped: Bool) throws {
        let history = [session(daysAgo: 3, weight: 60, reps: [10, 10, 10])]
        var today = session(daysAgo: 0, weight: 50, reps: [8, 8])
        var recorded = RecordedExerciseTarget(
            sets: Array(repeating: .init(weightKg: 50, reps: 8, targetRPE: 6), count: 2),
            unavailableSetIndices: []
        )
        recorded.isReducedDay = !capped
        recorded.performedSetIDs = Dictionary(uniqueKeysWithValues: today.entries[0].sets.enumerated().map {
            ($0.offset, $0.element.id)
        })
        today.entries[0].recordedStrengthTarget = recorded
        today.entries[0].countsForProgression = false
        if capped { today.rotationCap = .init(action: .capped, maximumRPE: 6) }
        let result = review(today, target: target(60, [10, 10, 10]), history: history)
        #expect(result.exercises.first?.outcome == .met)
        #expect(result.exercisesOnTarget == 1 && result.exercisesWithTarget == 1)
        #expect(ExerciseExposure.history(of: bench.id, in: history + [today]).map(\.sets)
            == ExerciseExposure.history(of: bench.id, in: history).map(\.sets))
        #expect(result.exercises.first?.statusBefore == result.exercises.first?.statusAfter)

        today.entries[0].sets[1].reps = 7
        #expect(review(today, target: nil, history: history).exercises.first?.outcome == .below(repsShort: 1))
        today.entries[0].sets[1].reps = 8
        today.entries[0].sets[1].weightKg = 45
        #expect(review(today, target: nil, history: history).exercises.first?.outcome == .below(repsShort: 0))
        today.entries[0].sets.removeLast()
        #expect(review(today, target: nil, history: history).exercises.first?.outcome == .unfinished)
    }

    @Test func legacyReducedTargetsWithoutSetLinksStillUseTheRecordedDose() {
        var today = session(daysAgo: 0, weight: 50, reps: [8, 8])
        var recorded = RecordedExerciseTarget(
            sets: Array(repeating: .init(weightKg: 50, reps: 8, targetRPE: 6), count: 2),
            unavailableSetIndices: []
        )
        recorded.isReducedDay = true
        today.entries[0].recordedStrengthTarget = recorded
        today.entries[0].countsForProgression = false
        #expect(review(today, target: target(60, [10, 10, 10]), history: []).exercises.first?.outcome == .met)
        today.entries[0].recordedStrengthTarget = nil
        today.rotationCap = .init(action: .capped, maximumRPE: 6)
        // A cap alone cannot reconstruct the original adapted prescription.
        #expect(review(today, target: target(60, [10, 10, 10]), history: []).exercises.first?.outcome == .noTarget)
    }

    @Test func totalsAdherenceAndComparison() {
        let previous = session(daysAgo: 7, weight: 60, reps: [10, 10, 10])
        let today = session(daysAgo: 0, weight: 62.5, reps: [10, 10, 10])
        let result = review(today, target: target(62.5, [8, 8, 8]), history: [previous])
        #expect(result.workingSets == 3)
        #expect(result.tonnageKg == 1_875)
        #expect(result.previousTonnageKg == 1_800)
        #expect(result.previous?.id == previous.id)
        #expect(result.effectiveSets[.chest] == 3)
        #expect(result.effectiveSets[.triceps] == 1.5)
        #expect(result.exercisesOnTarget == 1)
        #expect(result.exercisesWithTarget == 1)
    }

    @Test func recordsAreBestEstimatesOrRepsAtALoad() {
        let history = [session(daysAgo: 3, weight: 60, reps: [10, 10, 10])]
        let heavier = review(session(daysAgo: 0, weight: 65, reps: [10, 9, 9]), target: nil, history: history)
        guard case .estimatedOneRepMax = heavier.exercises.first?.records.first else {
            Issue.record("expected an estimated 1RM record")
            return
        }
        let firstTime = review(session(daysAgo: 0, weight: 65, reps: [10]), target: nil, history: [])
        #expect(firstTime.exercises.first?.records == [])
    }

    @Test func repsAtALoadCountOnlyWhenHigher() {
        // The heavier session keeps the best estimated 1RM; the lighter one sets the reps to beat at 60 kg.
        let history = [session(daysAgo: 6, weight: 70, reps: [5]), session(daysAgo: 3, weight: 60, reps: [8, 8])]
        let more = review(session(daysAgo: 0, weight: 60, reps: [9]), target: nil, history: history)
        #expect(more.exercises.first?.records == [.repsAtWeight(weightKg: 60, reps: 9, previousReps: 8)])
        let equal = review(session(daysAgo: 0, weight: 60, reps: [8]), target: nil, history: history)
        #expect(equal.exercises.first?.records == [])
        let lower = review(session(daysAgo: 0, weight: 60, reps: [7]), target: nil, history: history)
        #expect(lower.exercises.first?.records == [])
    }

    @Test func volumeRecordNeedsMoreThanEverySessionBefore() {
        let history = [
            session(daysAgo: 10, weight: 60, reps: [10, 10, 10, 10]),  // 2 400 kg, the best so far
            session(daysAgo: 3, weight: 60, reps: [10, 10, 10]),
        ]
        let more = review(session(daysAgo: 0, weight: 60, reps: [10, 10, 10, 10, 5]), target: nil, history: history)
        #expect(more.exercises.first?.records == [.volume(kg: 2_700, previousKg: 2_400)])
        let equal = review(session(daysAgo: 0, weight: 60, reps: [10, 10, 10, 10]), target: nil, history: history)
        #expect(equal.exercises.first?.records == [])
        let lower = review(session(daysAgo: 0, weight: 60, reps: [10, 10, 10]), target: nil, history: history)
        #expect(lower.exercises.first?.records == [])
        let first = review(session(daysAgo: 0, weight: 60, reps: [10, 10, 10, 10, 10]), target: nil, history: [])
        #expect(first.exercises.first?.records == [])
    }

    @Test func aBestSetComesBeforeAVolumeRecord() {
        let history = [session(daysAgo: 3, weight: 60, reps: [10, 10, 10])]
        let result = review(session(daysAgo: 0, weight: 65, reps: [10, 10, 10]), target: nil, history: history)
        let records = result.exercises.first?.records ?? []
        #expect(records.count == 2)
        guard case .estimatedOneRepMax = records.first, case .volume(1_950, 1_800) = records.last else {
            Issue.record("expected a 1RM record, then a volume record; got \(records)")
            return
        }
    }

    @Test func nextTargetCountsThisSession() {
        let history = [session(daysAgo: 3, weight: 60, reps: [11, 11, 11])]
        let today = session(daysAgo: 0, weight: 60, reps: [12, 12, 12])
        let next = review(today, target: target(60, [12, 12, 12]), history: history).exercises.first?.nextTarget
        #expect(next?.sets.first?.weightKg == 62.5)  // top of 8–12 reached
    }
}
