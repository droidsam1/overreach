import Analytics
import Domain
import Foundation
import Testing

@Suite("Strength-priority order")
struct PriorityExerciseOrderTests {
    let triceps = UUID()
    let bench = UUID()
    let curl = UUID()

    @Test func benchAfterTricepsAndCurlPriority() throws {
        let routine = Routine(name: "Upper", exerciseIDs: [triceps, bench, curl])
        for priority in [bench, curl] {
            let result = try #require(PriorityExerciseOrder.assess(
                routine: routine, goal: TrainingGoal(kind: .strength, priorityLifts: [priority]),
                earlierWorkCanMove: true
            ))
            #expect(result.proposed.exerciseIDs.first == priority)
            #expect(result.original == routine)
            #expect(result.reasons.map(\.level) == [.moderate, .heuristic])
        }
    }

    @Test func twoPrioritiesKeepTheirRelativeOrderAndPrescriptions() throws {
        let routine = Routine(name: "Upper", exerciseIDs: [triceps, curl, bench], prescriptions: [
            RoutinePrescription(exerciseID: bench, scheme: .linearLoad(sets: 5, reps: 3, targetRPE: 8),
                                restSeconds: 180),
        ], holds: [
            RoutineHold(exerciseID: triceps, sets: 2, seconds: 30),
        ])
        let result = try #require(PriorityExerciseOrder.assess(
            routine: routine, goal: TrainingGoal(kind: .strength, priorityLifts: [bench, curl]),
            earlierWorkCanMove: true
        ))
        #expect(result.proposed.exerciseIDs == [curl, bench, triceps])
        #expect(result.proposed.id == routine.id)
        #expect(result.proposed.prescriptions == routine.prescriptions)
        #expect(result.proposed.holds == routine.holds)
    }

    @Test func missingUnknownHypertrophyOrIntentionalOrderGivesNoConclusion() {
        let routine = Routine(name: "Power first", exerciseIDs: [triceps, bench])
        let goal = TrainingGoal(kind: .strength, priorityLifts: [bench])
        #expect(PriorityExerciseOrder.assess(routine: routine, goal: goal) == nil)
        #expect(PriorityExerciseOrder.assess(
            routine: routine, goal: goal, orderIsKnown: false, earlierWorkCanMove: true
        ) == nil)
        #expect(PriorityExerciseOrder.assess(
            routine: routine, goal: TrainingGoal(kind: .hypertrophy, priorityLifts: [bench]),
            earlierWorkCanMove: true
        ) == nil)
        #expect(PriorityExerciseOrder.assess(
            routine: routine, goal: TrainingGoal(kind: .strength, priorityLifts: [UUID()]),
            earlierWorkCanMove: true
        ) == nil)
        #expect(PriorityExerciseOrder.assess(routine: routine, goal: nil, earlierWorkCanMove: true) == nil)
        #expect(PriorityExerciseOrder.assess(
            routine: Routine(name: "Skill", exerciseIDs: [triceps, bench], kind: .skill),
            goal: goal, earlierWorkCanMove: true
        ) == nil)
    }
}
