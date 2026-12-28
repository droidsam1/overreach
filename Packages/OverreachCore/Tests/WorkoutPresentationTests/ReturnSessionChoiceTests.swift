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
@Suite("Declining the return-after-break session")
struct ReturnSessionChoiceTests {
    private let day = CalendarDay(year: 2026, month: 12, day: 22)
    private let squat = Exercise(name: "Back Squat", primaryMuscles: [.quadriceps], equipment: .barbell)

    enum WeekDose: CaseIterable {
        case deload, plannedWeek
    }

    @Test(arguments: WeekDose.allCases, [false, true])
    func originalMatchesAPlainStart(_ week: WeekDose, resumed: Bool) async throws {
        let routine = routine
        let store = store()
        var profile = AthleteProfile()
        switch week {
        case .deload:
            profile.deloads = [DeloadRecord(start: day, days: 7)]
        case .plannedWeek:
            profile.declaredBlocks = [TrainingBlock(
                focus: .strength, start: day, plannedWeeks: 2, isDeclared: true,
                weekAdjustments: [.init(week: 1, setsMultiplier: 0.5, rpeOffset: -2)]
            )]
        }
        try await store.save(profile)
        let routines = RoutinesModel(routines: store, exercises: store, profiles: store, workouts: store,
                                     clock: { day.startDate() })
        await routines.load()
        let daysOff = try #require(routines.returnAfterBreakDays)

        let plain = model(store, draft: DraftStore())
        await plain.start(routine)
        let target = try #require(plain.exercises.first?.target)
        #expect(target.sets.count == 2)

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
        #expect((workout.deloadNotice != nil) == (week == .deload))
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
