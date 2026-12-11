import Analytics

import Domain

import Foundation

import Testing

@Suite("Explicit paired sets")
struct PairedSetsTests {
    private let firstExercise = Exercise(name: "Curl", primaryMuscles: [.biceps], progressionProfile: .isolation)
    private let secondExercise = Exercise(name: "Extension", primaryMuscles: [.triceps], progressionProfile: .isolation)

    @Test func requiresKnownNonCompetingAccessoriesAndProtectsPriorities() {
        #expect(PairedSets.eligible(firstExercise, secondExercise))
        #expect(!PairedSets.eligible(firstExercise, secondExercise, priorities: [firstExercise.id]))
        for profile in [ExerciseProgressionProfile.primary, .power, .compound, .conditioning] {
            var heavy = firstExercise
            heavy.progressionProfile = profile
            #expect(!PairedSets.eligible(heavy, secondExercise))
        }
        var unknown = firstExercise
        unknown.primaryMuscles = []
        #expect(!PairedSets.eligible(unknown, secondExercise))
        unknown.primaryMuscles = [.shoulders]
        #expect(!PairedSets.eligible(unknown, secondExercise))
        unknown.primaryMuscles = [.biceps]
        unknown.secondaryMuscles = [.biceps]
        #expect(!PairedSets.eligible(unknown, secondExercise))
        unknown.secondaryMuscles = [.triceps]
        #expect(!PairedSets.eligible(unknown, secondExercise))
        #expect(PairedSets.evidence.map(\.level) == [.moderate, .heuristic])
    }

    @Test func unequalRoundsHaveSoloTailsAndNoPercentageDiscount() {
        let pair = ExercisePair(
            first: firstExercise.id, second: secondExercise.id, roundSeconds: 120,
            firstRecoverySeconds: 120, secondRecoverySeconds: 90)
        let steps = PairedSets.order(pair, firstCount: 3, secondCount: 2)
        #expect(
            steps.map(\.exerciseID) == [
                firstExercise.id, secondExercise.id, firstExercise.id, secondExercise.id, firstExercise.id,
            ])
        #expect(steps.map(\.round) == [1, 1, 2, 2, 3])
        #expect(steps.map(\.setIndex) == [0, 0, 1, 1, 2])
        let duration = PairedSets.duration(pair, firstCount: 3, secondCount: 2, setSeconds: 30...30)
        #expect(duration.paired == 450...450)
        #expect(duration.serial == 480...480)
        #expect(duration.possibleSaving == 0...30)
        var longer = pair
        longer.roundSeconds = 600
        #expect(PairedSets.duration(longer, firstCount: 3, secondCount: 2).possibleSaving == 0...0)
        #expect(PairedSets.order(pair, firstCount: 0, secondCount: 0).isEmpty)
    }

    @Test func recoveryOverridesShortTransitionsAndSoloTailUsesItsOwnReference() {
        let pair = ExercisePair(
            first: firstExercise.id, second: secondExercise.id, transitionSeconds: 15, roundSeconds: 30,
            firstRecoverySeconds: 180, secondRecoverySeconds: 120)
        #expect(
            PairedSets.pause(pair, previous: firstExercise.id, next: secondExercise.id, elapsedSinceNext: nil) == 15)
        #expect(
            PairedSets.pause(pair, previous: secondExercise.id, next: firstExercise.id, elapsedSinceNext: 45) == 135)
        #expect(PairedSets.pause(pair, previous: firstExercise.id, next: secondExercise.id, elapsedSinceNext: 30) == 90)
        #expect(PairedSets.pause(pair, previous: firstExercise.id, next: firstExercise.id, elapsedSinceNext: 0) == 180)
        #expect(
            PairedSets.pause(pair, previous: secondExercise.id, next: firstExercise.id, elapsedSinceNext: 240) == 30)
    }

    @Test func shorterSessionUsesPairRecoveryAndRetainsPendingRoundOrder() {
        let pair = ExercisePair(first: firstExercise.id, second: secondExercise.id, roundSeconds: 180,
                                firstRecoverySeconds: 180, secondRecoverySeconds: 120)
        let first = ShorterSession.ExerciseWork(id: pair.first,
                                               rows: (0..<3).map { _ in .init(id: UUID()) }, restSeconds: 180)
        let second = ShorterSession.ExerciseWork(id: pair.second,
                                                rows: (0..<2).map { _ in .init(id: UUID()) }, restSeconds: 120)
        let proposal = ShorterSession.propose([first, second], protected: [pair.first], budgetSeconds: 540,
                                             pairs: [pair])
        #expect(proposal.beforeSeconds == 570)
        #expect(proposal.afterSeconds == 510)
        #expect(proposal.status == .withinEstimate)
        #expect(proposal.pairs == [pair])
        #expect(PairedSets.remainingSeconds(pair,
            first: [.init(isPending: false), .init(), .init()], second: [.init(), .init()]) == 510)
    }
}
