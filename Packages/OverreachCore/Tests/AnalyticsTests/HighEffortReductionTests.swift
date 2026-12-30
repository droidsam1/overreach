import Domain
import Foundation
import Testing
@testable import Analytics

private let start = Date(timeIntervalSince1970: 1_790_000_000)

private func exposure(
    _ reps: [Int], _ efforts: [Double?], weight: Double? = 15, day: Int = 0, kind: SetKind = .working
) -> ExerciseExposure {
    ExerciseExposure(date: start.addingTimeInterval(Double(day) * 86_400), sets: zip(reps, efforts).map {
        WorkoutSet(kind: kind, weightKg: weight, reps: $0, rpe: $1)
    })
}

private let pullUp = Exercise(name: "Pull Up", primaryMuscles: [.lats], equipment: .bodyweight)
private let range = ProgressionScheme.doubleProgression(sets: 3, minReps: 5, maxReps: 8, targetRPE: 7)
private let weighted = ProgressionSettings(scheme: range, incrementKg: 2.5)

private func target(_ weight: Double?, _ reps: Int, sets: Int = 3, rpe: Double = 7) -> [PlannedSet] {
    Array(repeating: PlannedSet(weightKg: weight, reps: reps, targetRPE: rpe), count: sets)
}

private let reduced = ProgressionReason.reducedAfterHighEffort(onReducedDay: false)

@Suite("Easier targets after high effort")
struct HighEffortReductionTests {
    private func next(_ history: [ExerciseExposure], _ settings: ProgressionSettings = weighted) -> ExerciseTarget {
        ProgressionTargets.next(history: history, settings: settings)
    }

    @Test func farAboveTheTargetLowersRepsByTheTypicalShortOfReserve() {
        let result = next([exposure([8, 8, 7], [8.5, 10, 10])])
        #expect(result.sets == target(15, 5))
        #expect(result.reasons == [reduced])
    }

    @Test func smallerOrIsolatedMissesStillHold() {
        for efforts: [Double?] in [[8.5, 8.5, 8.5], [8, 8, 9.5], [nil, nil, nil]] {
            let result = next([exposure([8, 8, 7], efforts)])
            #expect(result.sets.first?.weightKg == 15)
            #expect(!result.reasons.contains(reduced))
        }
        #expect(next([exposure([8, 8, 7], [8.5, 8.5, 8.5])]).sets.map(\.reps) == [8, 8, 7])
    }

    @Test func oneNoisySetIsNotEnough() {
        for efforts: [Double?] in [[10, 7], [7, 10]] {
            let result = next([exposure([8, 8], efforts)])
            #expect(!result.reasons.contains(reduced))
        }
        #expect(next([exposure([8], [10])]).reasons == [reduced])
        #expect(next([exposure([8, 8], [10, 10])]).reasons == [reduced])
    }

    @Test func aLoadedTargetStaysOnTheGridAndNeverReachesZero() {
        #expect(next([exposure([5, 5, 5], [10, 10, 10], weight: 16)]).sets == target(12.5, 5))
        #expect(next([exposure([5, 5, 5], [10, 10, 10], weight: 3)]).sets == target(2.5, 5))
        let oneStep = next([exposure([5, 5, 5], [10, 10, 10], weight: 2.5)])
        #expect(oneStep.sets == target(2.5, 5))
        let belowTwice = next([
            exposure([4, 4, 4], [nil, nil, nil], weight: 2.5),
            exposure([4, 4, 4], [nil, nil, nil], weight: 2.5, day: 3),
        ])
        #expect(belowTwice.sets.allSatisfy { $0.weightKg == 2.5 })
    }

    @Test func assistedProgressRemovesHelpAndNeverGoesBelowNone() {
        let double = assistedSettings(range)
        #expect(double.incrementKg == 5)
        let top = [exposure([8, 8, 8], [7, 7, 7], weight: 20)]
        #expect(next(top, double).sets == target(15, 5))
        #expect(next([exposure([8, 8, 8], [7, 7, 7], weight: 3)], double).sets == target(0, 5))
        #expect(next([exposure([8, 8, 8], [7, 7, 7], weight: 0)], double).sets == target(0, 8))
        let linear = assistedSettings(.linearLoad(sets: 3, reps: 5, targetRPE: 8))
        #expect(next([exposure([5, 5, 5], [8, 8, 8], weight: 20)], linear).sets == target(15, 5, rpe: 8))
        // Unrated work does not take help away.
        let unrated = next([exposure([8, 8, 8], [nil, nil, nil], weight: 20)], double)
        #expect(unrated.sets == target(20, 8))
        let estimate = assistedSettings(.rpeBased(sets: 3, reps: 3, targetRPE: 8))
        let held = next([exposure([8, 8, 8], [7, 7, 7], weight: 20)], estimate)
        #expect(held.sets == target(20, 3, rpe: 8))
        #expect(held.reasons == [.holdAssistance])
    }

    @Test func anAssistedFirstSessionThatMissedTheRangeGetsMoreHelp() {
        let settings = assistedSettings(range)
        let missed = [exposure([3, 3, 3], [10, 10, 10], weight: 20)]
        let baseline = ProgressionTargets.next(history: missed, settings: settings, startFromBaseline: true)
        #expect(baseline.sets == target(25, 5))
        var chosen = settings
        chosen.requiresLoggedEffort = true
        #expect(next(missed, chosen).sets == target(25, 5))
    }

    private func assistedSettings(_ scheme: ProgressionScheme) -> ProgressionSettings {
        let assisted = Exercise(
            name: "Pull Up (Assisted)", primaryMuscles: [.lats], equipment: .machine,
            progressionProfile: .assistedBodyweight
        )
        return ProgressionTargets.settings(for: assisted, stored: nil, prescription: scheme)
    }

    @Test func failedSetsCountWithoutARating() {
        let result = next([exposure([8, 8, 8], [nil, nil, nil], kind: .failure)])
        #expect(result.sets == target(15, 5))
    }

    @Test func atTheBottomOfTheRangeTheLoadDropsOneStep() {
        let result = next([exposure([5, 5, 5], [10, 10, 10])])
        #expect(result.sets == target(12.5, 5))
        #expect(result.reasons == [reduced])
    }

    @Test func addedWeightOnABodyweightExerciseDropsEvenWithoutAConfiguredStep() {
        let settings = ProgressionTargets.settings(for: pullUp, stored: nil, prescription: range)
        #expect(settings.incrementKg == 0)
        #expect(next([exposure([5, 5, 5], [10, 10, 10])], settings).sets == target(12.5, 5))
    }

    @Test func unloadedWorkStaysAtTheBottomOfTheRange() {
        let settings = ProgressionTargets.settings(for: pullUp, stored: nil, prescription: range)
        #expect(next([exposure([8, 8, 7], [9, 10, 10], weight: nil)], settings).sets == target(0, 5))
        let floor = next([exposure([5, 5, 5], [10, 10, 10], weight: nil)], settings)
        #expect(floor.sets == target(0, 5))
        #expect(floor.reasons == [.repeatAfterHighEffort])
    }

    @Test func assistedWorkGetsMoreHelpNeverLess() {
        let assisted = Exercise(
            name: "Pull Up (Assisted)", primaryMuscles: [.lats], equipment: .machine,
            progressionProfile: .assistedBodyweight
        )
        let settings = ProgressionTargets.settings(for: assisted, stored: nil, prescription: range)
        let atFloor = next([exposure([5, 5, 5], [10, 10, 10], weight: 20)], settings)
        #expect(atFloor.sets == target(25, 5))
        let belowTwice = next([
            exposure([4, 4, 4], [nil, nil, nil], weight: 20),
            exposure([4, 4, 4], [nil, nil, nil], weight: 20, day: 3),
        ], ProgressionSettings(assistedCopyOf: settings, incrementKg: 5))
        #expect(belowTwice.sets == target(25, 5))
        #expect(belowTwice.reasons == [.belowRangeTwice])
    }

    @Test func linearLoadDropsOneStep() {
        let settings = ProgressionSettings(scheme: .linearLoad(sets: 3, reps: 5, targetRPE: 8), incrementKg: 2.5)
        let result = next([exposure([5, 5, 5], [10, 10, 10], weight: 100)], settings)
        #expect(result.sets == target(97.5, 5, rpe: 8))
        #expect(result.reasons == [reduced])
        let smaller = next([exposure([5, 5, 5], [9.5, 9.5, 9.5], weight: 100)], settings)
        #expect(smaller.reasons == [.holdLoadAfterHighEffort])
    }

    @Test(arguments: [
        ProgressionScheme.rpeBased(sets: 3, reps: 8, targetRPE: 7),
        ProgressionScheme.repCycle(sets: 3, repBlocks: [8, 6], targetRPE: 7),
    ])
    func estimateBasedSchemesNeverGoAboveTheLastLoadAfterHighEffort(scheme: ProgressionScheme) {
        let settings = ProgressionSettings(scheme: scheme, incrementKg: 2.5)
        let result = next([exposure([8, 8, 7], [7, 10, 10], weight: 100)], settings)
        #expect((result.sets.first?.weightKg ?? .infinity) <= 100)
        if result.sets.first?.reps == 8 { #expect((result.sets.first?.weightKg ?? .infinity) < 100) }
        #expect(result.reasons == [reduced])
    }

    @Test func aChosenPresetAndAFirstSessionAlsoGetEasier() {
        var chosen = weighted
        chosen.requiresLoggedEffort = true
        let history = [exposure([8, 8, 7], [8.5, 10, 10])]
        #expect(next(history, chosen).sets == target(15, 5))
        let baseline = ProgressionTargets.next(history: history, settings: weighted, startFromBaseline: true)
        #expect(baseline.sets == target(15, 5))
    }

    @Test func aPlanThatAsksForHarderEffortRaisesTheThreshold() {
        var last = exposure([8, 8, 8], [9, 9, 9])
        #expect(next([last]).reasons == [reduced])
        let exerciseID = UUID()
        var recorded = RecordedExerciseTarget(
            sets: [.init(weightKg: 15, reps: 8, targetRPE: 9)], unavailableSetIndices: []
        )
        recorded.isReducedDay = false
        let session = StrengthSession(name: "Hard week", startedAt: start, entries: [
            ExerciseEntry(exerciseID: exerciseID, sets: last.sets, recordedStrengthTarget: recorded)
        ])
        last = ExerciseExposure.history(of: exerciseID, in: [session])[0]
        #expect(next([last]).reasons == [.repeatAfterHighEffort])
    }
}

private extension ProgressionSettings {
    init(assistedCopyOf settings: ProgressionSettings, incrementKg: Double) {
        self = settings
        self.incrementKg = incrementKg
        assistanceStepKg = incrementKg
    }
}

@Suite("High effort on reduced days")
struct ReducedDayEffortTests {
    private let exerciseID = UUID()
    /// A full session that earned one more rep per set.
    private var full: StrengthSession {
        StrengthSession(name: "Pull", startedAt: start, entries: [
            ExerciseEntry(exerciseID: exerciseID, sets: (0..<3).map { _ in
                WorkoutSet(weightKg: 15, reps: 7, rpe: 7)
            })
        ])
    }

    private func reducedDay(
        day: Int, weight: Double = 15, reps: Int = 8, rpe: Double = 10, performed: Int = 2,
        differentEquipment: Bool = false, capped: Bool = false
    ) -> StrengthSession {
        let sets = (0..<performed).map { _ in WorkoutSet(weightKg: weight, reps: reps, rpe: rpe) }
        var recorded = RecordedExerciseTarget(
            sets: Array(repeating: .init(weightKg: weight, reps: reps, targetRPE: 6), count: 2),
            unavailableSetIndices: [], differentEquipment: differentEquipment
        )
        recorded.isReducedDay = true
        recorded.performedSetIDs = Dictionary(
            uniqueKeysWithValues: sets.enumerated().map { ($0.offset, $0.element.id) }
        )
        var session = StrengthSession(
            name: "Pull", startedAt: start.addingTimeInterval(Double(day) * 86_400),
            entries: [ExerciseEntry(
                exerciseID: exerciseID, sets: sets, countsForProgression: false, recordedStrengthTarget: recorded
            )]
        )
        if capped { session.rotationCap = .init(action: .capped, maximumRPE: 6) }
        return session
    }

    private func next(_ sessions: [StrengthSession]) -> ExerciseTarget {
        ProgressionTargets.next(
            history: ExerciseExposure.history(of: exerciseID, in: sessions), settings: weighted
        )
    }

    @Test func clearlyHardReducedWorkLowersTheNextTarget() {
        #expect(next([full]).sets == target(15, 8))
        let result = next([full, reducedDay(day: 3)])
        #expect(result.sets == target(15, 5))
        #expect(result.reasons == [.reducedAfterHighEffort(onReducedDay: true)])
        // A heavier load that was too hard says the same about the target load.
        #expect(next([full, reducedDay(day: 3, weight: 17.5)]).sets == target(15, 5))
    }

    @Test func atTheBottomOfTheRangeAHardReducedDayLowersTheLoad() {
        #expect(next([full, reducedDay(day: 3, reps: 5)]).sets == target(12.5, 5))
    }

    @Test func easyLighterOrOtherwiseExcludedWorkChangesNothing() {
        let unchanged = next([full])
        for other in [
            reducedDay(day: 3, rpe: 6), reducedDay(day: 3, rpe: 8.5), reducedDay(day: 3, weight: 12.5),
            reducedDay(day: 3, performed: 1), reducedDay(day: 3, differentEquipment: true),
            reducedDay(day: 3, capped: true),
        ] {
            #expect(next([full, other]) == unchanged)
        }
        #expect(next([reducedDay(day: 3)]).reasons == [.noHistory])
    }

    @Test func aHardDayAtTheLoweredLoadLowersAgainButTheSameEvidenceDoesNot() {
        let first = reducedDay(day: 3, reps: 5)
        #expect(next([full, first]).sets == target(12.5, 5))
        #expect(next([full, first, reducedDay(day: 6, weight: 12.5, reps: 5)]).sets == target(10, 5))
        #expect(next([full, first, reducedDay(day: 6, reps: 5)]).sets == target(12.5, 5))
        #expect(next([full, first, reducedDay(day: 6, weight: 12.5, reps: 5, rpe: 6)]).sets == target(12.5, 5))
    }

    @Test func reducedDaysAroundASessionOnOtherEquipmentStillCount() {
        var other = RecordedExerciseTarget(sets: [], unavailableSetIndices: [], differentEquipment: true)
        other.isReducedDay = false
        let elsewhere = StrengthSession(name: "Pull", startedAt: start.addingTimeInterval(4 * 86_400), entries: [
            ExerciseEntry(
                exerciseID: exerciseID, sets: [WorkoutSet(weightKg: 30, reps: 8, rpe: 7)],
                equipmentAdjustedTarget: other
            )
        ])
        #expect(next([full, reducedDay(day: 3), elsewhere]).sets == target(15, 5))
        #expect(next([full, elsewhere, reducedDay(day: 6)]).sets == target(15, 5))
    }

    @Test func earlierReasonsSurviveAReducedDayButNotClaimsOfProgress() {
        var settings = weighted
        settings.scheme = .linearLoad(sets: 3, reps: 8, targetRPE: 7)
        func lowered(_ sessions: [StrengthSession]) -> ExerciseTarget {
            ProgressionTargets.next(
                history: ExerciseExposure.history(of: exerciseID, in: sessions), settings: settings
            )
        }
        let missed = lowered([full, reducedDay(day: 3)])
        #expect(missed.sets == target(12.5, 8))
        #expect(missed.reasons == [
            .reducedAfterHighEffort(onReducedDay: true), .repeatAfterMiss(consecutiveMisses: 1),
        ])
        let completed = StrengthSession(name: "Pull", startedAt: start, entries: [
            ExerciseEntry(exerciseID: exerciseID, sets: (0..<3).map { _ in WorkoutSet(weightKg: 15, reps: 8, rpe: 7) })
        ])
        let progressed = lowered([completed, reducedDay(day: 3, weight: 17.5)])
        #expect(progressed.reasons == [.reducedAfterHighEffort(onReducedDay: true)])
        #expect(progressed.sets.first?.weightKg == 15)
    }

    @Test func aLaterFullSessionReplacesTheReducedDayEvidence() {
        var later = full
        later = StrengthSession(
            name: later.name, startedAt: start.addingTimeInterval(6 * 86_400), entries: later.entries
        )
        #expect(next([full, reducedDay(day: 3), later]).sets == target(15, 8))
    }
}
