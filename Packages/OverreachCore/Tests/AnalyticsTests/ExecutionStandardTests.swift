import Analytics
import Domain
import Foundation
import Testing

struct ExecutionStandardTests {
    private let lift = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell)
    private let date = Date(timeIntervalSince1970: 1_700_000_000)

    private func session(_ sets: [WorkoutSet], day: Int) -> StrengthSession {
        let start = date.addingTimeInterval(Double(day) * 86_400)
        return StrengthSession(name: "Push", startedAt: start, endedAt: start.addingTimeInterval(60),
                               entries: [ExerciseEntry(exerciseID: lift.id, sets: sets)])
    }

    @Test func changedExecutionCannotAdvanceOrCountAsAMiss() {
        let settings = ProgressionSettings(scheme: .doubleProgression(sets: 1, minReps: 6, maxReps: 8, targetRPE: 8),
                                           incrementKg: 2.5)
        let baseline = (0..<5).map { session([WorkoutSet(weightKg: 100, reps: 8, rpe: 8)], day: $0) }
        let changed = WorkoutSet(weightKg: 120, reps: 8, rpe: 8, differentExecutionStandard: true)
        let final = session([changed], day: 5)
        let before = ExerciseExposure.history(of: lift.id, in: baseline)
        let history = ExerciseExposure.history(of: lift.id, in: baseline + [final])
        #expect(history == before)
        #expect(ExposureIndex(sessions: baseline + [final]).progressionExposures(of: lift.id) == before)
        #expect(ProgressionTargets.next(history: history, settings: settings).sets.first?.weightKg == 102.5)
        #expect(StallDetection.facts(history: history, settings: settings)?.misses
            == StallDetection.facts(history: before, settings: settings)?.misses)
        #expect(ExerciseExposure.excludedSessions(of: lift.id, in: [final])[.differentExecutionStandard] == 1)
        #expect(final.entries[0].sets == [changed])
        #expect(StrengthMetrics.tonnage(of: final.entries[0].sets) == 960)
        let raw = StrengthPerformance.recordedSets(in: [final], through: final.startedAt.addingTimeInterval(60))
        #expect(raw.map(\.setID) == [changed.id])
        #expect(StrengthPerformance.records(in: raw, matching: .heaviestLoad).isEmpty)
    }

    @Test func comparableSiblingAndUnspecifiedLegacySetsRemainEligible() {
        let settings = ProgressionSettings(scheme: .doubleProgression(sets: 1, minReps: 6, maxReps: 8, targetRPE: 8),
                                           incrementKg: 2.5)
        let standard = WorkoutSet(weightKg: 100, reps: 8, rpe: 8)
        let changed = WorkoutSet(weightKg: 120, reps: 8, rpe: 8, differentExecutionStandard: true)
        let final = session([standard, changed], day: 0)
        let history = ExerciseExposure.history(of: lift.id, in: [final])
        #expect(history.first?.sets == [standard])
        #expect(ProgressionTargets.next(history: history, settings: settings).sets.first?.weightKg == 102.5)
        let raw = StrengthPerformance.recordedSets(in: [final], through: final.startedAt.addingTimeInterval(60))
        #expect(raw.count == 2)
        #expect(StrengthPerformance.record(in: raw, matching: .heaviestLoad)?.setID == standard.id)
        #expect(StrengthMetrics.tonnage(of: final.entries[0].sets) == 1760)
        let indexed = ExposureIndex(sessions: [final])
        #expect(indexed.exposures(of: lift.id).first?.sets == [standard, changed])
        #expect(indexed.exposures(of: lift.id).first?.bestEstimatedOneRepMax
            == history.first?.bestEstimatedOneRepMax)
        let target = ExerciseTarget(sets: [PlannedSet(weightKg: 100, reps: 8, targetRPE: 8)], reasons: [])
        let review = SessionReviewer.review(final, targets: [lift.id: target], history: [], exercises: [lift],
                                            settings: [lift.id: settings])
        #expect(review.exercises.first?.outcome == .met)
        #expect(review.exercises.first?.done.sets == [standard, changed])
        #expect(review.tonnageKg == 1760)
        #expect(review.exercises.first?.nextTarget.sets.first?.weightKg == 102.5)
    }
    @Test func incompleteStandardLinearWorkDoesNotAccumulateMisses() {
        let settings = ProgressionSettings(scheme: .linearLoad(sets: 2, reps: 8, targetRPE: 8), incrementKg: 2.5)
        let baseline = session([WorkoutSet(weightKg: 100, reps: 8, rpe: 8),
                                WorkoutSet(weightKg: 100, reps: 8, rpe: 8)], day: 0)
        let partial = (1...3).map { day in
            session([WorkoutSet(weightKg: 100, reps: 8, rpe: 8),
                     WorkoutSet(weightKg: 120, reps: 8, rpe: 8, differentExecutionStandard: true)], day: day)
        }
        let history = ExerciseExposure.history(of: lift.id, in: [baseline] + partial)
        let next = ProgressionTargets.next(history: history, settings: settings)
        let prior = ProgressionTargets.next(history: Array(history.prefix(1)), settings: settings)
        #expect(next == prior)
        #expect(next.sets.first?.weightKg == 102.5)
    }

    @Test func linkedMissCannotBeReplacedByAnExtraStandardSet() {
        let settings = ProgressionSettings(scheme: .linearLoad(sets: 2, reps: 8, targetRPE: 8), incrementKg: 2.5)
        let changed = WorkoutSet(weightKg: 120, reps: 8, rpe: 8, differentExecutionStandard: true)
        let missed = WorkoutSet(weightKg: 100, reps: 6, rpe: 8)
        let extra = WorkoutSet(weightKg: 100, reps: 8, rpe: 8)
        var final = session([changed, missed, extra], day: 0)
        var recorded = RecordedExerciseTarget(
            sets: Array(repeating: .init(weightKg: 100, reps: 8, targetRPE: 8), count: 2),
            unavailableSetIndices: []
        )
        recorded.performedSetIDs = [0: changed.id, 1: missed.id]
        final.entries[0].recordedStrengthTarget = recorded
        let review = SessionReviewer.review(final, history: [], exercises: [lift], settings: [lift.id: settings])
        #expect(review.exercises.first?.outcome == .below(repsShort: 2))
        #expect(review.exercises.first?.done.sets == [changed, missed, extra])
    }
    @Test func adjustedTargetsDoNotCountChangedExecutionOrShiftUnavailablePositions() {
        let settings = ProgressionSettings(scheme: .linearLoad(sets: 2, reps: 8, targetRPE: 8), incrementKg: 2.5)
        let baseline = (0..<5).map { day in
            session([WorkoutSet(weightKg: 100, reps: 8, rpe: 8),
                     WorkoutSet(weightKg: 100, reps: 8, rpe: 8)], day: day)
        }
        let standard = WorkoutSet(weightKg: 100, reps: 8, rpe: 8)
        let changed = WorkoutSet(weightKg: 120, reps: 8, rpe: 8, differentExecutionStandard: true)
        var final = session([changed, standard], day: 5)
        final.entries[0].equipmentAdjustedTarget = RecordedExerciseTarget(
            sets: Array(repeating: .init(weightKg: 100, reps: 8, targetRPE: 8), count: 3),
            unavailableSetIndices: [0]
        )
        var control = session([standard], day: 5)
        control.entries[0].equipmentAdjustedTarget = RecordedExerciseTarget(
            sets: Array(repeating: .init(weightKg: 100, reps: 8, targetRPE: 8), count: 3),
            unavailableSetIndices: [0, 1]
        )
        let history = ExerciseExposure.history(of: lift.id, in: baseline + [final])
        let reference = ExerciseExposure.history(of: lift.id, in: baseline + [control])
        #expect(StallDetection.facts(history: history, settings: settings)?.misses
            == StallDetection.facts(history: reference, settings: settings)?.misses)
    }
    @Test func legacyRecordsKeepTheirPreviousEligibility() {
        let set = WorkoutSet(weightKg: 100, reps: 8)
        var final = session([set], day: 0)
        final.entries[0].countsForProgression = false
        final.entries[0].equipmentAdjustedTarget = RecordedExerciseTarget(
            sets: [], unavailableSetIndices: [], differentEquipment: true
        )
        let raw = StrengthPerformance.recordedSets(in: [final], through: final.startedAt.addingTimeInterval(60))
        #expect(StrengthPerformance.record(in: raw, matching: .heaviestLoad)?.setID == set.id)
    }

    @Test func unadjustedStallStillCountsMissedComparableSibling() {
        let settings = ProgressionSettings(scheme: .linearLoad(sets: 2, reps: 8, targetRPE: 8), incrementKg: 2.5)
        let baseline = (0..<5).map { day in
            session([WorkoutSet(weightKg: 100, reps: 8, rpe: 8),
                     WorkoutSet(weightKg: 100, reps: 8, rpe: 8)], day: day)
        }
        let changed = WorkoutSet(weightKg: 120, reps: 8, rpe: 8, differentExecutionStandard: true)
        let missed = WorkoutSet(weightKg: 102.5, reps: 6, rpe: 8)
        var final = session([missed, changed], day: 5)
        var recorded = RecordedExerciseTarget(sets: [], unavailableSetIndices: [])
        recorded.performedSetIDs = [0: changed.id, 1: missed.id]
        final.entries[0].recordedStrengthTarget = recorded
        let history = ExerciseExposure.history(of: lift.id, in: baseline + [final])
        #expect(ExposureIndex(sessions: baseline + [final]).progressionExposures(of: lift.id) == history)
        #expect(StallDetection.facts(history: history, settings: settings)?.lastShortfall == 2)
    }
    @Test func adjustedStallUsesStrengthLinksWhenEquipmentTargetHasNone() {
        let settings = ProgressionSettings(scheme: .linearLoad(sets: 2, reps: 8, targetRPE: 8), incrementKg: 2.5)
        let baseline = (0..<5).map { day in
            session([WorkoutSet(weightKg: 100, reps: 8, rpe: 8),
                     WorkoutSet(weightKg: 100, reps: 8, rpe: 8)], day: day)
        }
        let changed = WorkoutSet(weightKg: 120, reps: 8, rpe: 8, differentExecutionStandard: true)
        let missed = WorkoutSet(weightKg: 100, reps: 6, rpe: 8)
        var final = session([missed, changed], day: 5)
        let target = RecordedExerciseTarget(
            sets: Array(repeating: .init(weightKg: 100, reps: 8, targetRPE: 8), count: 2),
            unavailableSetIndices: []
        )
        var linked = target
        linked.performedSetIDs = [0: changed.id, 1: missed.id]
        final.entries[0].recordedStrengthTarget = linked
        final.entries[0].equipmentAdjustedTarget = target
        let history = ExerciseExposure.history(of: lift.id, in: baseline + [final])
        #expect(StallDetection.facts(history: history, settings: settings)?.lastShortfall == 2)
    }

    @Test func reviewIgnoresUnavailablePrescriptionPositions() {
        let settings = ProgressionSettings(scheme: .linearLoad(sets: 2, reps: 8, targetRPE: 8), incrementKg: 2.5)
        let changed = WorkoutSet(weightKg: 120, reps: 8, rpe: 8, differentExecutionStandard: true)
        let standard = WorkoutSet(weightKg: 100, reps: 8, rpe: 8)
        var final = session([changed, standard], day: 0)
        var target = RecordedExerciseTarget(
            sets: Array(repeating: .init(weightKg: 100, reps: 8, targetRPE: 8), count: 3),
            unavailableSetIndices: [0]
        )
        target.performedSetIDs = [1: changed.id, 2: standard.id]
        final.entries[0].recordedStrengthTarget = target
        let review = SessionReviewer.review(final, history: [], exercises: [lift], settings: [lift.id: settings])
        #expect(review.exercises.first?.outcome == .met)
    }
    @Test func partialStandardFailuresCountTowardLinearReset() {
        let settings = ProgressionSettings(scheme: .linearLoad(sets: 2, reps: 8, targetRPE: 8), incrementKg: 2.5)
        let baseline = session([WorkoutSet(weightKg: 100, reps: 8, rpe: 8),
                                WorkoutSet(weightKg: 100, reps: 8, rpe: 8)], day: 0)
        let partial = (1...3).map { day in
            session([WorkoutSet(weightKg: 102.5, reps: 6, rpe: 8),
                     WorkoutSet(weightKg: 120, reps: 8, rpe: 8, differentExecutionStandard: true)], day: day)
        }
        let history = ExerciseExposure.history(of: lift.id, in: [baseline] + partial)
        let next = ProgressionTargets.next(history: history, settings: settings)
        #expect(next.reasons == [.resetAfterMisses(consecutiveMisses: 3)])
        #expect((next.sets.first?.weightKg ?? 0) < 102.5)
    }
}
