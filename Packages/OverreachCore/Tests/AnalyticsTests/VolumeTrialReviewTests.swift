import Analytics
import Domain
import Foundation
import Testing

@Suite("Volume trial follow-up")
struct VolumeTrialReviewTests {
    private var calendar: Calendar {
        var value = Calendar(identifier: .iso8601)
        value.timeZone = .gmt
        return value
    }

    private struct Fixture {
        let trial: VolumeTrial
        let block: TrainingBlock
        let exercise: Exercise
        let routine: UUID
    }

    private func fixture() -> Fixture {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest])
        let routine = UUID()
        let start = CalendarDay(year: 2026, month: 1, day: 5)
        let variant = TrainingBlock.RoutineVariant(routineID: routine, reason: .volumeExperiment, exercises: [
            .init(exerciseID: exercise.id, workingSets: 4, expectedWorkingSets: 3),
        ])
        let entries = [3, 4].map { VolumeTrial.Entry(week: $0, variant: variant) }
        let block = TrainingBlock(focus: .hypertrophy, start: start, plannedWeeks: 5, isDeclared: true,
                                  routineIDs: [routine], weekAdjustments: entries.map {
            .init(week: $0.week, routineVariants: [$0.variant])
        })
        return .init(trial: .init(blockStart: start, entries: entries), block: block,
                     exercise: exercise, routine: routine)
    }

    private func sessions(_ trial: VolumeTrial, exercise: Exercise, routine: UUID, reps: Int) -> [StrengthSession] {
        let start = trial.blockStart.startDate(in: calendar)
        return (0..<4).map { week in
            let date = start.addingTimeInterval(Double(week * 7 + 1) * 86400)
            let sets = (0..<(week < 2 ? 3 : 4)).map { _ in
                WorkoutSet(weightKg: 80, reps: week < 2 ? 8 : reps, rpe: 8)
            }
            return StrengthSession(name: "Upper", startedAt: date, endedAt: date.addingTimeInterval(3600),
                                   entries: [.init(exerciseID: exercise.id, sets: sets)], routineID: routine)
        }
    }

    @Test func outcomesAndBoundary() throws {
        let fixture = fixture()
        let trial = fixture.trial
        let block = fixture.block
        let exercise = fixture.exercise
        let routine = fixture.routine
        let window = try #require(VolumeTrialReview.window(trial, calendar: calendar))
        #expect(window.originalSets == 6 && window.plannedSets == 8)
        func read(_ reps: Int, sessions override: [StrengthSession]? = nil,
                  blocks: [TrainingBlock]? = nil, now: Date? = nil) -> VolumeTrialReview.Reading? {
            VolumeTrialReview.evaluate(trial, blocks: blocks ?? [block],
                sessions: override ?? sessions(trial, exercise: exercise, routine: routine, reps: reps),
                exercises: [exercise.id: exercise], match: .init(loadKg: 80, effort: 8...8),
                confirmsCoverage: true, confirmsContext: true, now: now ?? window.end, calendar: calendar)
        }
        #expect(read(10)?.result == .improved)
        #expect(read(6)?.result == .worse)
        #expect(read(8)?.result == .indeterminate)
        #expect(read(10)?.completedSets == 8)
        #expect(read(10, now: window.end.addingTimeInterval(-1)) == nil)
        var missed = sessions(trial, exercise: exercise, routine: routine, reps: 10)
        missed.removeLast()
        #expect(read(10, sessions: missed)?.missedWeeks == 1)
        #expect(read(10, sessions: missed)?.result == .indeterminate)
        var undone = block
        undone.weekAdjustments = []
        #expect(read(10, blocks: [undone])?.result == .indeterminate)
    }
}
