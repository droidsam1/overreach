import Analytics
import Domain
import Foundation
import Testing

@Suite("Equipment-adjusted strength targets")
struct EquipmentLoadAlternativeTests {
    private let original = PlannedSet(weightKg: 47.5, reps: 8, targetRPE: 8)

    @Test func cableRowUsesTheClosestWholeRepAtTheSelectableLoad() throws {
        let alternative = try #require(
            EquipmentLoadAlternative(sets: Array(repeating: original, count: 3), scheme: .default, availableKg: 45)
        )
        #expect(alternative.sets == Array(repeating: PlannedSet(weightKg: 45, reps: 10, targetRPE: 8), count: 3))
        #expect(!alternative.changesDemand)
    }

    @Test func boundsAndFixedRepsAreExplicit() throws {
        let lighter = try #require(EquipmentLoadAlternative(sets: [original], scheme: .default, availableKg: 40))
        #expect(lighter.sets.first?.reps == 12)
        #expect(lighter.changesDemand)
        let fixed = ProgressionScheme.linearLoad(sets: 1, reps: 8, targetRPE: 8)
        let irregular = try #require(EquipmentLoadAlternative(sets: [original], scheme: fixed, availableKg: 43.75))
        #expect(irregular.sets.first?.weightKg == 43.75)
        #expect(irregular.sets.first?.reps == 8)
        #expect(irregular.changesDemand)
        #expect(EquipmentLoadAlternative(sets: [original], scheme: .default, availableKg: 0) == nil)
    }

    @Test func historyScoresTheAlternativeAndDoesNotCountUnavailableLoadsAsMisses() throws {
        let row = Exercise(name: "Cable Row", primaryMuscles: [.back], equipment: .cable)
        let history = (0..<5).map { day in
            let target = RecordedExerciseTarget(
                sets: [
                    .init(weightKg: 47.5, reps: 8, targetRPE: 8),
                    .init(weightKg: 45, reps: 10, targetRPE: 8),
                ],
                unavailableSetIndices: [0]
            )
            let sets = [WorkoutSet(weightKg: 45, reps: 9, rpe: 8), WorkoutSet(weightKg: 45, reps: 10, rpe: 8)]
            return StrengthSession(
                name: "Pull", startedAt: Date(timeIntervalSince1970: Double(day) * 86_400),
                entries: [ExerciseEntry(exerciseID: row.id, sets: sets, equipmentAdjustedTarget: target)]
            )
        }
        let settings = ProgressionSettings(for: row)
        let exposures = ExerciseExposure.history(of: row.id, in: history)
        #expect(ExposureIndex(sessions: history).progressionExposures(of: row.id) == exposures)
        #expect(StallDetection.facts(history: exposures, settings: settings)?.misses == 0)
        let last = try #require(history.last)
        let backup = BackupDocument(createdAt: last.startedAt, sessions: [last])
        #expect(try BackupCodec.decode(BackupCodec.encode(backup)).sessions == [last])
        let review = SessionReviewer.review(last, history: history, exercises: [row], settings: [row.id: settings])
        #expect(review.exercises.first?.target?.sets.map(\.weightKg) == [47.5, 45])

        var mixed = history
        mixed[mixed.count - 1].entries[0].equipmentAdjustedTarget?.differentEquipment = true
        let mixedExposures = ExerciseExposure.history(of: row.id, in: mixed)
        #expect(StallDetection.facts(history: mixedExposures, settings: settings) == nil)
        #expect(ProgressionTargets.next(history: mixedExposures, settings: settings)
            == ProgressionTargets.next(history: Array(exposures.dropLast()), settings: settings))
    }
}
