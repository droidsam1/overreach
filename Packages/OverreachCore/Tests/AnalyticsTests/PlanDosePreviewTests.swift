import Analytics
import Domain
import Foundation
import Testing

@Suite("Fewer-session dose preview")
struct PlanDosePreviewTests {
    private let squat = Exercise(
        name: "Split squat", primaryMuscles: [.quadriceps], secondaryMuscles: [.glutes],
        movementPattern: .squat, progressionProfile: .unilateral
    )
    private let row = Exercise(name: "Row", primaryMuscles: [.lats], movementPattern: .horizontalPull)

    private func routine(_ exercise: Exercise, sets: Int) -> Routine {
        Routine(name: exercise.name, exerciseIDs: [exercise.id], prescriptions: [
            .init(exerciseID: exercise.id, scheme: .linearLoad(sets: sets, reps: 8, targetRPE: 8)),
        ])
    }

    private func block(_ routines: [Routine], weeks: Int? = 1) -> TrainingBlock {
        TrainingBlock(
            focus: .hypertrophy, start: CalendarDay(year: 2026, month: 12, day: 1), plannedWeeks: weeks,
            isDeclared: true, routineIDs: routines.map(\.id), sessionsPerWeek: 3
        )
    }

    private func preview(_ block: TrainingBlock, routines: [Routine]) -> PlanDosePreview {
        PlanDosePreview.fewerSessions(
            to: 2, block: block, routines: routines, exercises: [squat.id: squat, row.id: row], exerciseSettings: [:]
        )
    }

    @Test func threeToTwoUsesActualPartialRotationAndUnilateralSets() throws {
        let routines = [routine(squat, sets: 3), routine(row, sets: 5), routine(squat, sets: 7)]
        let dose = preview(block(routines), routines: routines)
        #expect(dose.reducesDose == true)
        #expect(dose.before?.weekly.workingSets == 15)
        #expect(dose.after?.weekly.workingSets == 8)
        #expect(dose.before?.weekly.directSets[.quadriceps] == 10)
        #expect(dose.after?.weekly.directSets[.quadriceps] == 3)
        #expect(dose.after?.weekly.fractionalSets[.glutes] == 1.5)
        // The row dose is preserved even though total and squat dose fall.
        #expect(dose.before?.weekly.directSets[.lats] == dose.after?.weekly.directSets[.lats])
        let openEnded = preview(block(routines, weeks: nil), routines: routines)
        #expect(openEnded.before?.weekly.workingSets == 15)
        #expect(openEnded.after?.weekly.workingSets == 10)
        let finite = preview(block(routines, weeks: 2), routines: routines)
        #expect(finite.after?.weekly.workingSets == 9)
    }

    @Test func preservingDoseRequiresASeparateExplicitRoutineChange() {
        let routines = [routine(squat, sets: 2), routine(row, sets: 2), routine(squat, sets: 2)]
        let plan = block(routines, weeks: nil)
        let dose = preview(plan, routines: routines)
        #expect(dose.before?.weekly.workingSets == 6)
        #expect(dose.after?.weekly.workingSets == 4)
        #expect(dose.reducesDose == true)
        var changed = plan
        changed.sessionsPerWeek = 2
        let redesigned = routines.map { original in
            var routine = original
            routine.setPrescriptions(original.exerciseIDs.map {
                .init(exerciseID: $0, scheme: .linearLoad(sets: 3, reps: 8, targetRPE: 8))
            })
            return routine
        }
        let preserved = MuscleBalance.projection(
            block: changed, routines: redesigned, exercises: [squat.id: squat, row.id: row], exerciseSettings: [:]
        )
        #expect(preserved?.weekly.workingSets == dose.before?.weekly.workingSets)
        #expect(preserved?.weekly.fractionalSets == dose.before?.weekly.fractionalSets)
    }

    @Test func optionalSessionsAreNotCountedAsRequiredDose() {
        let routines = [routine(squat, sets: 3), routine(row, sets: 5)]
        var plan = block(routines)
        plan.minSessionsPerWeek = 2
        plan.maxSessionsPerWeek = 4
        plan.optionalRoutineIDs = [UUID()]
        let dose = preview(plan, routines: routines)
        #expect(dose.hasOptionalSessions)
        #expect(dose.before?.weekly.workingSets == 11)
        #expect(dose.after?.weekly.workingSets == 8)
        let changed = PlanReviewer.applying(.fewerSessions(from: 3, perWeek: 2), to: plan, in: [plan])
        #expect(changed.first?.routineIDs == plan.routineIDs)
        #expect(changed.first?.optionalRoutineIDs == plan.optionalRoutineIDs)
        #expect(changed.first?.strengthWindows == plan.strengthWindows)
    }

    @Test func missingInputsAndTemporaryDoseNeverProduceUnsupportedTotals() {
        let routine = routine(squat, sets: 3)
        var plan = block([routine])
        #expect(preview(plan, routines: []).unknowns == [.routines])
        let missingExercise = PlanDosePreview.fewerSessions(
            to: 2, block: plan, routines: [routine], exercises: [:], exerciseSettings: [:]
        )
        #expect(missingExercise.unknowns == [.exercises])
        #expect(missingExercise.reducesDose == nil)
        plan.weekAdjustments = [.init(week: 1, setsMultiplier: 0.5)]
        #expect(preview(plan, routines: [routine]).unknowns == [.weekOverrides])
        #expect(preview(plan, routines: [routine]).before == nil)
    }

    @Test func unspecifiedPrescriptionsUseKnownDefaultsOrReportUnavailableSettings() {
        let routine = Routine(name: "Squat", exerciseIDs: [squat.id])
        let plan = block([routine])
        let unknown = PlanDosePreview.fewerSessions(
            to: 2, block: plan, routines: [routine], exercises: [squat.id: squat], exerciseSettings: nil
        )
        #expect(unknown.unknowns == [.settings])
        #expect(unknown.after == nil)
        #expect(preview(plan, routines: [routine]).after != nil)
    }

    @Test func selectedWeekMatchesLaunchedTargetsWithoutRedistribution() throws {
        let squatRoutine = routine(squat, sets: 3)
        let rowRoutine = routine(row, sets: 5)
        let routines = [squatRoutine, rowRoutine]
        var plan = block(routines, weeks: 4)
        plan.optionalRoutineIDs = [UUID()]
        plan.weekAdjustments = [.init(week: 2, setsMultiplier: 0.5, routineVariants: [
            .init(routineID: squatRoutine.id, reason: .deload, exercises: [
                .init(exerciseID: squat.id, workingSets: 4),
            ]),
        ])]
        let day = CalendarDay(year: 2026, month: 12, day: 9)
        let maintenance = StrengthMaintenanceIntent(
            start: day, end: day, review: day, priority: .busySchedule,
            exerciseIDs: [row.id], muscleGroups: [.lats],
            doses: [.init(routineID: rowRoutine.id, exerciseID: row.id, originalSets: 5, sets: 2)]
        )
        let dose = PlanDosePreview.fewerSessions(
            to: 1, block: plan, routines: routines, exercises: [squat.id: squat, row.id: row],
            exerciseSettings: [:], evaluationDay: day, maintenance: maintenance,
            calendar: Calendar(identifier: .gregorian)
        )
        let adjustment = try #require(plan.adjustment(week: 2))
        let variant = try #require(AdaptedRoutineTargets.variant(in: adjustment, routineID: squatRoutine.id))
        let squatTarget = RoutineExerciseTargets.resolve(
            squat, sessions: [], stored: nil,
            context: .init(routine: squatRoutine, focus: squatRoutine.focus, dose: .variant(variant))
        )
        let rowTarget = RoutineExerciseTargets.resolve(
            row, sessions: [], stored: nil,
            context: .init(routine: rowRoutine, focus: rowRoutine.focus, dose: .plannedWeek(2, adjustment),
                           maintenanceSets: 2)
        )
        #expect(squatTarget.sets.count == 4)
        #expect(rowTarget.sets.count == 2)
        #expect(dose.selectedWeek == 2)
        #expect(dose.hasOptionalSessions)
        #expect(dose.before?.weekly.workingSets == Double(squatTarget.sets.count + 2 * rowTarget.sets.count))
        #expect(dose.after?.weekly.workingSets == Double(rowTarget.sets.count))
        #expect(dose.after?.weekly.directSets[.quadriceps] == nil)
        #expect(plan.routineIDs == routines.map(\.id))
        let rounded = MuscleBalance.weekProjection(
            block: plan, context: .init(week: 2, day: day), routines: routines,
            exercises: [squat.id: squat, row.id: row], exerciseSettings: [:]
        )
        #expect(rounded?.weekly.workingSets == 10) // Row starts week two and repeats; 5 × 0.5 rounds to 3.
        let base = MuscleBalance.projection(
            block: plan, routines: routines, exercises: [squat.id: squat, row.id: row], exerciseSettings: [:]
        )
        #expect(dose.baseWeeklySets == base?.weekly.workingSets)
        #expect(base?.weekly.workingSets != dose.before?.weekly.workingSets)
    }

    @Test func omittedVariantDoesNotRedistributeAndMissingDayRemainsUnknown() {
        let first = routine(squat, sets: 3)
        let second = routine(row, sets: 5)
        var plan = block([first, second])
        plan.weekAdjustments = [.init(week: 1, routineVariants: [
            .init(routineID: first.id, reason: .deload, exercises: [.init(exerciseID: squat.id, omitted: true)]),
        ])]
        let day = plan.start
        let dose = PlanDosePreview.fewerSessions(
            to: 1, block: plan, routines: [first, second], exercises: [squat.id: squat, row.id: row],
            exerciseSettings: [:], evaluationDay: day
        )
        #expect(dose.before?.weekly.workingSets == 5)
        #expect(dose.after?.weekly.workingSets == 0)
        #expect(preview(plan, routines: [first, second]).unknowns == [.weekOverrides])
    }

    @Test func highSingleSessionWorkIsNotRedistributedOrHidden() {
        let routine = routine(squat, sets: 12)
        let dose = preview(block([routine]), routines: [routine])
        #expect(dose.hasHighSessionVolume)
        #expect(dose.after?.sessions.first?.workingSets == 12)
        #expect(dose.after?.weekly.workingSets == 24)
    }
}
