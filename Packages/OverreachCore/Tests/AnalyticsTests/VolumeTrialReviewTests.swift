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

    private func fixture(delta: Int = 1) -> Fixture {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest])
        let routine = UUID()
        let start = CalendarDay(year: 2026, month: 1, day: 5)
        let variant = TrainingBlock.RoutineVariant(routineID: routine, reason: .volumeExperiment, exercises: [
            .init(exerciseID: exercise.id, workingSets: 3 + delta, expectedWorkingSets: 3),
        ])
        let entries = [3, 4].map { VolumeTrial.Entry(week: $0, variant: variant) }
        let block = TrainingBlock(focus: .hypertrophy, start: start, plannedWeeks: 5, isDeclared: true,
                                  routineIDs: [routine], weekAdjustments: entries.map {
            .init(week: $0.week, routineVariants: [$0.variant])
        })
        return .init(trial: .init(blockStart: start, entries: entries), block: block,
                     exercise: exercise, routine: routine)
    }

    private func sessions(_ trial: VolumeTrial, exercise: Exercise, routine: UUID,
                          reps: Int, delta: Int = 1) -> [StrengthSession] {
        let start = trial.blockStart.startDate(in: calendar)
        return (0..<4).map { week in
            let date = start.addingTimeInterval(Double(week * 7 + 1) * 86400)
            let sets = (0..<(week < 2 ? 3 : 3 + delta)).map { _ in
                WorkoutSet(weightKg: 80, reps: week < 2 ? 8 : reps, rpe: 8)
            }
            var entry = ExerciseEntry(exerciseID: exercise.id, sets: sets)
            if week >= 2 {
                let targets = sets.map { _ in
                    RecordedExerciseTarget.Set(weightKg: 80, reps: reps, targetRPE: 8)
                }
                var target = RecordedExerciseTarget(sets: targets, unavailableSetIndices: [])
                let links = sets.enumerated().map { ($0.offset, $0.element.id) }
                target.performedSetIDs = Dictionary(uniqueKeysWithValues: links)
                target.isVolumeTrialIncrease = delta > 0
                target.isReducedDay = delta < 0
                target.isVolumeTrialReduction = delta < 0
                entry.recordedStrengthTarget = target
                entry.countsForProgression = false
            }
            return StrengthSession(name: "Upper", startedAt: date, endedAt: date.addingTimeInterval(3600),
                                   entries: [entry], routineID: routine)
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
    @Test(arguments: [-1, 1]) func recordedTrialTargetsRemainExcludedFromProgression(delta: Int) throws {
        let data = fixture(delta: delta)
        let window = try #require(VolumeTrialReview.window(data.trial, calendar: calendar))
        let history = sessions(data.trial, exercise: data.exercise, routine: data.routine, reps: 10, delta: delta)
        let reading = try #require(VolumeTrialReview.evaluate(
            data.trial, blocks: [data.block], sessions: history, exercises: [data.exercise.id: data.exercise],
            match: .init(loadKg: 80, effort: 8...8), confirmsCoverage: true, confirmsContext: true,
            now: window.end, calendar: calendar
        ))
        #expect(reading.result == .improved)
        #expect(!history[2].entries[0].countsForProgression)
        var incomplete = history
        incomplete[2].entries[0].recordedStrengthTarget?.performedSetIDs = [:]
        let rejected = VolumeTrialReview.evaluate(
            data.trial, blocks: [data.block], sessions: incomplete, exercises: [data.exercise.id: data.exercise],
            match: .init(loadKg: 80, effort: 8...8), confirmsCoverage: true, confirmsContext: true,
            now: window.end, calendar: calendar
        )
        #expect(rejected?.result == .indeterminate)
    }
}
