import Analytics
import Domain
import Foundation
import Testing

@Suite("Temporary volume trials")
struct VolumeTrialPlannerTests {
    private let exercise = Exercise(name: "Split squat", primaryMuscles: [.quadriceps],
                                    secondaryMuscles: [.glutes], movementPattern: .squat,
                                    progressionProfile: .unilateral)
    private let other = Exercise(name: "Row", primaryMuscles: [.lats], movementPattern: .horizontalPull,
                                 progressionProfile: .compound)
    private let calendar = Calendar(identifier: .gregorian)
    private let start = CalendarDay(year: 2026, month: 12, day: 1)

    private func fixture() -> (Routine, TrainingBlock) {
        let routine = Routine(name: "A", exerciseIDs: [exercise.id, other.id], prescriptions: [
            .init(exerciseID: exercise.id, scheme: .linearLoad(sets: 3, reps: 8, targetRPE: 8)),
            .init(exerciseID: other.id, scheme: .linearLoad(sets: 2, reps: 8, targetRPE: 8)),
        ])
        let block = TrainingBlock(focus: .hypertrophy, start: start, plannedWeeks: 5, isDeclared: true,
                                  routineIDs: [routine.id])
        return (routine, block)
    }

    private func preview(_ block: TrainingBlock, _ routine: Routine, delta: Int = 1,
                         weeks: ClosedRange<Int> = 2...3) -> VolumeTrialPlanner.Preview? {
        VolumeTrialPlanner.preview(block: block, routines: [routine],
                                   exercises: [exercise.id: exercise, other.id: other], settings: [:],
                                   maintenance: nil, routineID: routine.id, exerciseID: exercise.id,
                                   delta: delta, weeks: weeks, today: start, calendar: calendar)
    }

    @Test func rejectsPreviewWhenPartialHistoryChangesTheLoggedTargetCount() {
        let (original, block) = fixture()
        let routine = Routine(id: original.id, name: original.name, exerciseIDs: original.exerciseIDs)
        var settings = ProgressionSettings(scheme: .linearLoad(sets: 3, reps: 8, targetRPE: 8), incrementKg: 2.5)
        settings.requiresLoggedEffort = true
        let date = start.startDate(in: calendar)
        let session = StrengthSession(name: "Partial", startedAt: date, endedAt: date.addingTimeInterval(60), entries: [
            ExerciseEntry(exerciseID: exercise.id, sets: [
                WorkoutSet(weightKg: 50, reps: 8), WorkoutSet(weightKg: 50, reps: 8),
            ]),
        ])
        let target = RoutineExerciseTargets.resolve(
            exercise, sessions: [session], stored: settings, context: .init(routine: routine, focus: routine.focus)
        )
        #expect(target.sets.count == 2)
        let proposed = VolumeTrialPlanner.preview(
            block: block, routines: [routine], exercises: [exercise.id: exercise, other.id: other],
            settings: [exercise.id: settings],
            maintenance: nil, routineID: routine.id, exerciseID: exercise.id, delta: 1, weeks: 2...3,
            today: start, calendar: calendar, sessions: [session]
        )
        #expect(proposed == nil)
    }

    @Test(arguments: [-1, 1]) func targetsAndRollback(delta: Int) throws {
        let (routine, block) = fixture()
        let proposed = try #require(preview(block, routine, delta: delta))
        #expect(proposed.end == start.adding(days: 20, calendar: calendar))
        #expect(proposed.weeks.count == 2)
        #expect(proposed.weeks[0].after.directSets[.quadriceps] == Double(3 + delta))
        #expect(proposed.weeks[0].after.directSets[.lats] == 2)
        var profile = AthleteProfile()
        profile.declaredBlocks = [block]
        try VolumeTrialPlanner.apply(proposed, to: &profile, today: start, calendar: calendar)
        let installed = try #require(profile.declaredBlocks.first?.adjustment(week: 2)?.routineVariants?.first)
        let target = RoutineExerciseTargets.resolve(
            exercise, sessions: [], stored: nil, context: .init(routine: routine, dose: .variant(installed))
        )
        #expect(target.sets.count == 3 + delta)
        let untouched = RoutineExerciseTargets.resolve(
            other, sessions: [], stored: nil, context: .init(routine: routine, dose: .variant(installed))
        )
        #expect(untouched.sets.count == 2)
        let backup = BackupDocument(createdAt: Date(), profile: profile, routines: [routine])
        let restored = try BackupCodec.decode(BackupCodec.encode(backup))
        #expect(restored.profile == profile)
        #expect(restored.routines == [routine])
        let trial = try #require(restored.profile.volumeTrial)
        trial.undo(in: &profile.declaredBlocks, today: start.adding(days: 8, calendar: calendar), calendar: calendar)
        #expect(profile.declaredBlocks == [block])
    }

    @Test func refusesConflictsAndLeavesConcurrentEditsAlone() throws {
        let (routine, block) = fixture()
        let proposed = try #require(preview(block, routine))
        #expect(preview(block, routine, delta: 2) == nil)
        #expect(preview(block, routine, weeks: 1...5) == nil)
        var changed = block
        changed.weekAdjustments = [.init(week: 2, setsMultiplier: 0.6)]
        #expect(preview(changed, routine) == nil)
        var profile = AthleteProfile()
        profile.declaredBlocks = [changed]
        #expect(throws: VolumeTrialPlanner.Conflict.self) {
            try VolumeTrialPlanner.apply(proposed, to: &profile, today: start, calendar: calendar)
        }
        profile.declaredBlocks = [block]
        try VolumeTrialPlanner.apply(proposed, to: &profile, today: start, calendar: calendar)
        profile.declaredBlocks[0].weekAdjustments[0].setsMultiplier = 0.8
        profile.declaredBlocks[0].weekAdjustments[1].routineVariants?[0].exercises[0].workingSets = 5
        proposed.trial.undo(in: &profile.declaredBlocks, today: start, calendar: calendar)
        #expect(profile.declaredBlocks[0].adjustment(week: 2)?.setsMultiplier == 0.8)
        let edited = profile.declaredBlocks[0].adjustment(week: 3)?.routineVariants?.first
        #expect(edited?.exercises.first?.workingSets == 5)
    }

    @Test func malformedRestoredWeeksAreIgnored() throws {
        let (routine, block) = fixture()
        let proposed = try #require(preview(block, routine))
        let variant = try #require(proposed.trial.entries.first?.variant)
        let malformed = VolumeTrial(blockStart: start, entries: [.init(week: .max, variant: variant)])
        let restored = try JSONDecoder().decode(VolumeTrial.self, from: JSONEncoder().encode(malformed))
        #expect(!restored.isActive(on: start, calendar: calendar))
        var blocks = [block]
        restored.undo(in: &blocks, today: start, calendar: calendar)
        #expect(blocks == [block])
    }

    @Test func rejectsMissingOrOversizedAdjacentExercises() {
        let (routine, block) = fixture()
        let adjacent = Routine(name: "Other", exerciseIDs: [other.id], prescriptions: [
            .init(exerciseID: other.id, scheme: .linearLoad(sets: Int.max, reps: 8, targetRPE: 8)),
        ])
        var expanded = block
        expanded.routineIDs.append(adjacent.id)
        for catalog in [[exercise.id: exercise, other.id: other], [exercise.id: exercise]] {
            let result = VolumeTrialPlanner.preview(
                block: expanded, routines: [routine, adjacent], exercises: catalog, settings: [:], maintenance: nil,
                routineID: routine.id, exerciseID: exercise.id, delta: 1, weeks: 2...3, today: start, calendar: calendar
            )
            #expect(result == nil)
        }
    }

    @Test(arguments: [-1, 1]) func guardedSetChangePreservesLoadsAndRequiresAStablePrescription(delta: Int) throws {
        let (routine, block) = fixture()
        let proposed = try #require(preview(block, routine, delta: delta))
        let variant = try #require(proposed.trial.entries.first?.variant)
        let override = try #require(variant.exercises.first)
        let set = PlannedSet(weightKg: 47, reps: 8, targetRPE: 8)
        let target = ExerciseTarget(sets: [set, set, set], reasons: [])
        let adjusted = AdaptedRoutineTargets.applied(override, to: target, incrementKg: 2.5)
        #expect(adjusted.sets == Array(repeating: set, count: 3 + delta))
        let unprescribed = Routine(id: routine.id, name: routine.name, exerciseIDs: routine.exerciseIDs)
        #expect(preview(block, unprescribed) == nil)
    }

    @Test func supersedingBlockRejectsConfirmation() throws {
        let (routine, block) = fixture()
        let proposed = try #require(preview(block, routine))
        var profile = AthleteProfile()
        profile.declaredBlocks = [
            block, .init(focus: .strength, start: start.adding(days: 7, calendar: calendar),
                         plannedWeeks: 2, isDeclared: true),
        ]
        #expect(throws: VolumeTrialPlanner.Conflict.self) {
            try VolumeTrialPlanner.apply(proposed, to: &profile, today: start, calendar: calendar)
        }
        #expect(profile.volumeTrial == nil)
    }

    @Test func changedPrescriptionAndSafetyCapWin() throws {
        let (routine, block) = fixture()
        let proposed = try #require(preview(block, routine))
        let variant = try #require(proposed.trial.entries.first?.variant)
        let changed = Routine(name: routine.name, exerciseIDs: routine.exerciseIDs, prescriptions: [
            .init(exerciseID: exercise.id, scheme: .linearLoad(sets: 1, reps: 8, targetRPE: 8)),
        ])
        let result = RoutineExerciseTargets.resolve(
            exercise, sessions: [], stored: nil, context: .init(routine: changed, dose: .variant(variant))
        )
        #expect(result.sets.count == 1)
        let capped = RoutineExerciseTargets.resolve(
            exercise, sessions: [], stored: nil,
            context: .init(routine: routine, dose: .variant(variant), maintenanceSets: 2)
        )
        #expect(capped.sets.count == 2)
        #expect(!RoutineSessionDose.variant(variant).isReduced)
    }

    @Test(arguments: [ExerciseProgressionProfile.conditioning, .isometric, .power])
    func reclassifiedExercisesIgnoreGuardedTrials(profile: ExerciseProgressionProfile) throws {
        let (routine, block) = fixture()
        let proposed = try #require(preview(block, routine))
        let variant = try #require(proposed.trial.entries.first?.variant)
        var edited = exercise
        edited.progressionProfile = profile
        let original = RoutineExerciseTargets.resolve(
            edited, sessions: [], stored: nil, context: .init(routine: routine)
        )
        let trial = RoutineExerciseTargets.resolve(
            edited, sessions: [], stored: nil, context: .init(routine: routine, dose: .variant(variant))
        )
        #expect(trial.sets == original.sets)
    }

    @Test func expiredWeeksRemainAndStaleConfirmationFails() throws {
        let (routine, block) = fixture()
        let proposed = try #require(preview(block, routine))
        var profile = AthleteProfile()
        profile.declaredBlocks = [block]
        let later = start.adding(days: 21, calendar: calendar)
        #expect(throws: VolumeTrialPlanner.Conflict.self) {
            try VolumeTrialPlanner.apply(proposed, to: &profile, today: later, calendar: calendar)
        }
        try VolumeTrialPlanner.apply(proposed, to: &profile, today: start, calendar: calendar)
        let installed = profile.declaredBlocks
        proposed.trial.undo(in: &profile.declaredBlocks, today: later, calendar: calendar)
        #expect(profile.declaredBlocks == installed)
    }
}
