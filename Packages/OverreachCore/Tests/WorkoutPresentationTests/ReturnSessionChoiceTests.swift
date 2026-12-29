import Domain
import Fixtures
import Foundation
import Testing
@testable import WorkoutPresentation

@MainActor
private final class DraftStore: WorkoutDraftStore {
    var data: Data?

    func readDraft() -> Data? { data }
    func writeDraft(_ data: Data?) { self.data = data }
}

@MainActor
@Suite("Return-after-break session and the week's dose")
struct ReturnSessionChoiceTests {
    private let day = CalendarDay(year: 2026, month: 12, day: 22)
    private let squat = Exercise(name: "Back Squat", primaryMuscles: [.quadriceps], equipment: .barbell)

    enum ReducedWeek: CaseIterable {
        case deload, fewerSets, easierEfforts
    }

    @Test(arguments: ReducedWeek.allCases)
    func aReducedWeekOffersNoReturnSession(_ week: ReducedWeek) async throws {
        let routine = routine
        let store = store()
        var profile = AthleteProfile()
        switch week {
        case .deload:
            profile.deloads = [DeloadRecord(start: day, days: 7)]
        case .fewerSets:
            profile = planned(.init(week: 1, setsMultiplier: 0.5))
        case .easierEfforts:
            profile = planned(.init(week: 1, rpeOffset: -2))
        }
        try await store.save(profile)
        let routines = routinesModel(store)
        await routines.load()
        #expect(routines.returnAfterBreakDays == nil)

        let plain = model(store, draft: DraftStore())
        await plain.start(routine)
        // A screen loaded before the week changed can still ask for the return session.
        let stale = model(store, draft: DraftStore())
        await stale.start(routine, returnAfterBreakDays: 21)

        #expect(stale.routinePreview == nil)
        #expect(stale.exercises.first?.target == plain.exercises.first?.target)
    }

    @Test(arguments: [false, true])
    func decliningKeepsAHarderPlannedWeek(resumed: Bool) async throws {
        let routine = routine
        let store = store()
        try await store.save(planned(.init(week: 1, setsMultiplier: 1.5)))
        let routines = routinesModel(store)
        await routines.load()
        let daysOff = try #require(routines.returnAfterBreakDays)

        let plain = model(store, draft: DraftStore())
        await plain.start(routine)
        let target = try #require(plain.exercises.first?.target)
        #expect(target.sets.count == 6)

        let draft = DraftStore()
        var workout = model(store, draft: draft)
        await workout.start(routine, returnAfterBreakDays: daysOff)
        #expect(workout.routinePreview != nil)
        workout.startPreviewedRoutine(adapted: false)
        #expect(workout.exercises.first?.target.sets == target.sets)
        if resumed {
            workout = model(store, draft: draft)
            await workout.load()
            await workout.resumeSavedWorkout()
        }

        await workout.setSessionFocus(.hypertrophy)

        #expect(workout.exercises.first?.target.sets == target.sets)
    }

    private func planned(_ adjustment: TrainingBlock.WeekAdjustment) -> AthleteProfile {
        AthleteProfile(declaredBlocks: [TrainingBlock(
            focus: .strength, start: day, plannedWeeks: 2, isDeclared: true, weekAdjustments: [adjustment]
        )])
    }

    private func routinesModel(_ store: TestStore) -> RoutinesModel {
        RoutinesModel(routines: store, exercises: store, profiles: store, workouts: store,
                      clock: { day.startDate() })
    }

    private var routine: Routine {
        Routine(name: "A", exerciseIDs: [squat.id], prescriptions: [
            RoutinePrescription(exerciseID: squat.id, scheme: .linearLoad(sets: 4, reps: 8, targetRPE: 9))
        ])
    }

    private func store() -> TestStore {
        let history = StrengthSession(
            name: "A", startedAt: day.adding(days: -21).startDate(),
            entries: [ExerciseEntry(exerciseID: squat.id, sets: [WorkoutSet(weightKg: 97.5, reps: 8, rpe: 9)])]
        )
        return TestStore(exercises: [squat], sessions: [history], routines: [routine])
    }

    private func model(_ store: TestStore, draft: DraftStore) -> WorkoutModel {
        WorkoutModel(
            workouts: store, exercises: store, progression: store, profiles: store, draftStore: draft,
            clock: { day.startDate() }
        )
    }
}
