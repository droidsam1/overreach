import Analytics
import Domain
import Testing

@Suite("Time and distance progression")
struct PerformanceProgressionTests {
    @Test func holdsAdvanceOnlyWithEffortAndUseSeconds() {
        #expect(PerformanceProgression.holds(previous: []) == [20, 20, 20])
        let sets = [
            WorkoutSet(rpe: 7, durationSeconds: 30),
            WorkoutSet(durationSeconds: 34),
            WorkoutSet(rpe: 6, durationSeconds: 58),
            WorkoutSet(kind: .failure, rpe: 7, durationSeconds: 30),
        ]
        #expect(PerformanceProgression.holds(previous: sets) == [35, 34, 60, 30])
        #expect(PerformanceProgression.holds(previous: sets, mayProgress: false) == [30, 34, 58, 30])
    }

    @Test func intervalsAdvanceOnlyOneMeasure() {
        let sets = [
            WorkoutSet(rpe: 7, durationSeconds: 120, distanceMeters: 500),
            WorkoutSet(rpe: 8, durationSeconds: 120, distanceMeters: 500),
            WorkoutSet(rpe: 7, durationSeconds: 100),
        ]
        let targets = PerformanceProgression.intervals(previous: sets)
        #expect(targets.map(\.distanceMeters) == [510, 500, nil])
        #expect(targets.map(\.durationSeconds) == [120, 120, 102])
        #expect(targets.allSatisfy { $0.reps == nil })
    }
}
