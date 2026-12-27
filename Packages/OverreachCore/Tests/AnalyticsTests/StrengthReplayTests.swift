@testable import Analytics
import Domain
import Foundation
import Testing

/// Fixed histories for the comparator table in docs/design/progression-engine.md.
struct StrengthReplayTests {
    private let bench = ProgressionSettings(
        scheme: .linearLoad(sets: 3, reps: 6, targetRPE: 8), incrementKg: 2.5, isMainLift: true, focus: .strength
    )
    private let accessory = ProgressionSettings(incrementKg: 5, focus: .hypertrophy)

    private func target(_ kg: Double, _ reps: Int = 6) -> PlannedSet {
        PlannedSet(weightKg: kg, reps: reps, targetRPE: 8)
    }

    /// Ask after each nonfinal set. Decline every offer so all comparators see the same actual work.
    private func replay(
        _ plan: PlannedSet, settings: ProgressionSettings, efforts: [Double?], reps: [Int]? = nil,
        reduced: Bool = false, offers: [IntraSessionAdjustment.Proposal?]
    ) -> [WorkoutSet] {
        let range: ClosedRange<Int>? = switch settings.scheme {
        case let .doubleProgression(_, minimum, maximum, _): minimum...maximum
        default: nil
        }
        let sets = efforts.enumerated().map { index, effort in
            WorkoutSet(weightKg: plan.weightKg, reps: reps?[index] ?? plan.reps, rpe: effort)
        }
        var recent: [IntraSessionAdjustment.Observation] = []
        let proposals = sets.dropLast().map { set in
            recent.append(.init(target: plan, weightKg: set.weightKg, reps: set.reps, rpe: set.rpe))
            return IntraSessionAdjustment.suggest(
                next: plan, recent: recent, incrementKg: settings.incrementKg,
                repRange: range, allowsIncrease: !reduced
            )
        }
        #expect(proposals == offers)
        return sets
    }

    private func checkNext(
        _ sets: [WorkoutSet], settings: ProgressionSettings, expected: PlannedSet, reason: ProgressionReason
    ) {
        let exposure = ExerciseExposure(date: .distantPast, sets: sets)
        let next = ProgressionTargets.next(history: [exposure], settings: settings)
        #expect(next.sets == Array(repeating: expected, count: 3))
        #expect(next.reasons == [reason])
    }

    @Test func easyPairWithMatchedStrengthAndHypertrophyPrescriptions() {
        let hypertrophy = ProgressionSettings(
            scheme: .doubleProgression(sets: 3, minReps: 6, maxReps: 10, targetRPE: 8),
            incrementKg: 2.5, focus: .hypertrophy
        )
        let offers: [IntraSessionAdjustment.Proposal?] = [
            nil, .init(target: target(102.5), reason: .repeatedLowEffort)
        ]
        let strengthSets = replay(target(100), settings: bench, efforts: [7, 7, 8], offers: offers)
        let growthSets = replay(target(100), settings: hypertrophy, efforts: [7, 7, 8], offers: offers)
        checkNext(strengthSets, settings: bench, expected: target(102.5), reason: .allRepsCompleted)
        checkNext(growthSets, settings: hypertrophy, expected: target(100, 7), reason: .addRepsBeforeLoad)
    }

    @Test func hardSetMissAndMissingEffort() {
        let hard = replay(
            target(100), settings: bench, efforts: [9.5, 8, 8],
            offers: [.init(target: target(100), reason: .restBeforeNextSet), nil]
        )
        let miss = replay(
            target(100), settings: bench, efforts: [10, 8, 8], reps: [5, 6, 6],
            offers: [.init(target: target(90), reason: .immediateReduction), nil]
        )
        checkNext(hard, settings: bench, expected: target(100), reason: .holdLoadAfterHighEffort)
        checkNext(miss, settings: bench, expected: target(100), reason: .repeatAfterMiss(consecutiveMisses: 1))
        let missing = replay(target(100), settings: bench, efforts: [nil, nil, nil], offers: [nil, nil])
        checkNext(missing, settings: bench, expected: target(100), reason: .repeatWithoutEffort)
    }

    @Test func reducedDayKeepsProgressionFromTheLastFullSession() {
        let exerciseID = UUID()
        let full = Array(repeating: WorkoutSet(weightKg: 97.5, reps: 6, rpe: 8), count: 3)
        let reduced = replay(target(100), settings: bench, efforts: [7, 7, 8], reduced: true, offers: [nil, nil])
        // Mirror WorkoutModel's countsForProgression flag on a completed reduced day.
        let sessions = [
            StrengthSession(name: "Bench", startedAt: Date(timeIntervalSince1970: 0), entries: [
                ExerciseEntry(exerciseID: exerciseID, sets: full)
            ]),
            StrengthSession(name: "Reduced", startedAt: Date(timeIntervalSince1970: 604_800), entries: [
                ExerciseEntry(exerciseID: exerciseID, sets: reduced, countsForProgression: false)
            ])
        ]
        let history = ExerciseExposure.history(of: exerciseID, in: sessions)
        #expect(history.map(\.sets) == [full])
        let next = ProgressionTargets.next(history: history, settings: bench)
        #expect(next.sets == Array(repeating: target(100), count: 3))
        #expect(next.reasons == [.allRepsCompleted])
    }

    @Test func coarseGridInsideAndAtTheTopOfTheRange() {
        let inside = replay(
            target(20, 10), settings: accessory, efforts: [7, 7, 8],
            offers: [nil, .init(target: target(20, 11), reason: .repeatedLowEffort)]
        )
        checkNext(inside, settings: accessory, expected: target(20, 11), reason: .addRepsBeforeLoad)
        let ceiling = replay(
            target(20, 12), settings: accessory, efforts: [7, 7, 8],
            offers: [nil, .init(target: target(20, 12), reason: .editNextSet)]
        )
        checkNext(ceiling, settings: accessory, expected: target(20, 12), reason: .repeatBeforeLargeRepRangeJump)
    }

    @Test func availableIncrementAndDemandDetermineTheCeilingTarget() {
        let inside = Array(repeating: WorkoutSet(weightKg: 20, reps: 10, rpe: 8), count: 3)
        checkNext(inside, settings: accessory, expected: target(20, 11), reason: .addRepsBeforeLoad)
        let ceiling = Array(repeating: WorkoutSet(weightKg: 20, reps: 12, rpe: 8), count: 3)
        checkNext(ceiling, settings: accessory, expected: target(20, 12), reason: .repeatBeforeLargeRepRangeJump)
        let fine = ProgressionSettings(incrementKg: 1, focus: .hypertrophy)
        checkNext(ceiling, settings: fine, expected: target(21, 8), reason: .topOfRangeReached(reps: 12))
    }

    @Test(arguments: [[9.5, 9.5, 9.5], [9.5, 9.5, 8]])
    func resetAfterHighEffortDoesNotReportMissingRepsOnly(lastRPE: [Double]) {
        // The second case ends in a real miss after two sessions with every rep done at high effort.
        let history = lastRPE.enumerated().map { week, rpe in
            let reps = rpe > 8 ? 6 : 5
            let sets = Array(repeating: WorkoutSet(weightKg: 100, reps: reps, rpe: rpe), count: 3)
            return ExerciseExposure(date: Date(timeIntervalSince1970: Double((week + 1) * 604_800)), sets: sets)
        }
        let next = ProgressionTargets.next(history: history, settings: bench)
        #expect(next.sets == Array(repeating: target(90), count: 3))
        #expect(next.reasons == [.resetAfterHighEffortOrMisses(consecutiveSessions: 3)])
    }

    @Test func fourIdenticalWeeksAtTheSameLoad() {
        var history: [ExerciseExposure] = []
        for week in 1...4 {
            let sets = replay(
                target(100), settings: bench, efforts: [8, 8, 10], reps: [6, 6, 5], offers: [nil, nil]
            )
            history.append(ExerciseExposure(date: Date(timeIntervalSince1970: Double(week * 604_800)), sets: sets))
            let next = ProgressionTargets.next(history: history, settings: bench)
            let reason: ProgressionReason = week < 3 ? .repeatAfterMiss(consecutiveMisses: week)
                : .resetAfterMisses(consecutiveMisses: week)
            #expect(next.sets == Array(repeating: target(week < 3 ? 100 : 90), count: 3))
            #expect(next.reasons == [reason])
        }
        #expect(StallDetection.status(history: history, settings: bench) == .stalled(suggestions: [
            .microload(incrementKg: 1.25), .switchToDoubleProgression, .swapVariation(weeks: 3...4),
            .deloadLift(loadReduction: 0.1)
        ]))
    }
}
