import Analytics
import Domain
import Foundation
import Testing

@Suite("Explicit routine variants")
struct AdaptedRoutineTargetsTests {
    private let exerciseID = UUID()
    private let routineID = UUID()
    private var base: ExerciseTarget {
        ExerciseTarget(sets: (0..<4).map { _ in PlannedSet(weightKg: 100, reps: 6, targetRPE: 8) },
                       reasons: [.allRepsCompleted])
    }

    @Test func inheritsUnspecifiedTargetsAndOnlyChangesChosenRoutine() {
        let variant = TrainingBlock.RoutineVariant(
            routineID: routineID, reason: .returnAfterDeload,
            exercises: [.init(exerciseID: exerciseID, workingSets: 2)]
        )
        let week = TrainingBlock.WeekAdjustment(week: 2, routineVariants: [variant])
        #expect(AdaptedRoutineTargets.variant(in: week, routineID: routineID) == variant)
        #expect(AdaptedRoutineTargets.variant(in: week, routineID: UUID()) == nil)
        #expect(AdaptedRoutineTargets.applied(nil, to: base) == base)
        let adapted = AdaptedRoutineTargets.applied(variant.exercises.first, to: base)
        #expect(adapted.sets == Array(base.sets.prefix(2)))
    }

    @Test func recalculatesLoadForResultingRepsAndEffort() throws {
        let override = TrainingBlock.ExerciseOverride(exerciseID: exerciseID, workingSets: 2, reps: 4, targetRPE: 6)
        let adapted = AdaptedRoutineTargets.applied(override, to: base, incrementKg: 2.5)
        // 6 @ 8 and 4 @ 6 both imply 8 reps to failure, so this load stays 100 kg.
        #expect(adapted.sets.count == 2)
        #expect(adapted.sets.first == PlannedSet(weightKg: 100, reps: 4, targetRPE: 6))
        let easier = AdaptedRoutineTargets.applied(
            .init(exerciseID: exerciseID, reps: 8, targetRPE: 6), to: base, incrementKg: 2.5
        )
        #expect(try #require(easier.sets.first?.weightKg) == 90)
        #expect(base.sets.count == 4 && base.sets.first?.reps == 6)
    }

    @Test func keepsAssistanceAndUnloadedTargets() {
        let override = TrainingBlock.ExerciseOverride(exerciseID: exerciseID, workingSets: 1, reps: 4, targetRPE: 6)
        let assisted = AdaptedRoutineTargets.applied(override, to: base, loadIsAssistance: true)
        #expect(assisted.sets.first?.weightKg == 100)
        let bodyweight = ExerciseTarget(sets: [.init(weightKg: nil, reps: 10, targetRPE: 8)], reasons: [])
        #expect(AdaptedRoutineTargets.applied(override, to: bodyweight).sets.first?.weightKg == nil)
        #expect(AdaptedRoutineTargets.applied(.init(exerciseID: exerciseID, omitted: true), to: base).sets.isEmpty)
    }

    @Test func expiresAtWeekAndBlockBoundaries() {
        let start = CalendarDay(year: 2026, month: 12, day: 1)
        let variant = TrainingBlock.RoutineVariant(routineID: routineID, reason: .deload, exercises: [])
        let block = TrainingBlock(focus: .strength, start: start, plannedWeeks: 2, isDeclared: true,
                                  routineIDs: [routineID],
                                  weekAdjustments: [.init(week: 1, routineVariants: [variant])])
        #expect(PlanWeekAdjustment.current(blocks: [block], today: start)?.adjustment.routineVariants == [variant])
        #expect(PlanWeekAdjustment.current(blocks: [block], today: start.adding(days: 7)) == nil)
        #expect(PlanWeekAdjustment.current(blocks: [block], today: start.adding(days: 14)) == nil)
    }
}
