import AIExchange
import Domain
import Foundation
import Testing

@Suite("AI coaching: sessions excluded from exposures")
struct AthleteAnalysisExclusionTests {
    private typealias Fixture = AthleteAnalysisFixture

    private static let lift = Exercise(name: "Sample Deadlift", primaryMuscles: [.hamstrings], equipment: .barbell)

    private func summary(_ entries: [[ExerciseEntry]]) throws -> AthleteAnalysis.ExerciseSummary {
        let sessions = entries.enumerated().map { index, entries in
            StrengthSession(
                name: "Sample session", startedAt: Fixture.time(Fixture.day(week: 0, weekday: index), hour: 18),
                entries: entries
            )
        }
        let pack = ContextPackBuilder.build(
            ContextInput(sessions: sessions, exercises: [Self.lift]), period: Fixture.firstDay...Fixture.lastDay,
            now: Fixture.time(Fixture.lastDay, hour: 20), calendar: Fixture.calendar
        )
        let analysis = AthleteAnalysisBuilder.build(pack, calendar: Fixture.calendar)
        let window = try #require(analysis.windows.last)
        return try #require(window.exercises.first)
    }

    private func entry(_ sets: [WorkoutSet], counts: Bool = true) -> ExerciseEntry {
        ExerciseEntry(exerciseID: Self.lift.id, sets: sets, countsForProgression: counts)
    }

    private let heavy = WorkoutSet(weightKg: 100, reps: 5, rpe: 7)

    @Test func saysWhyALiftDoneOnlyInExcludedSessionsHasNoExposures() throws {
        let summary = try summary([[entry([heavy], counts: false)], [entry([heavy, heavy], counts: false)]])
        #expect(summary.exposures == 0)
        #expect(summary.workingSets == 3)
        #expect(summary.excludedSessions == [.init(reason: "markedNotCounting", sessions: 2)])
    }

    @Test func countsEachSessionOnceByReason() throws {
        let timed = WorkoutSet(durationSeconds: 30)
        let summary = try summary([
            // One counting entry makes the session an exposure.
            [entry([heavy]), entry([heavy], counts: false)],
            [entry([heavy], counts: false), entry([heavy], counts: false)],
            [entry([timed])],
            [entry([WorkoutSet(kind: .dropSet, weightKg: 60, reps: 10)], counts: false)],
            // Warm-ups alone are not a working session.
            [entry([WorkoutSet(kind: .warmup, weightKg: 40, reps: 8)], counts: false)],
        ])
        #expect(summary.exposures == 1)
        #expect(summary.excludedSessions == [
            .init(reason: "markedNotCounting", sessions: 1), .init(reason: "noRepSets", sessions: 2),
        ])
    }

    @Test func blamesTheFlagWhenTheOnlyRepSetsDoNotCount() throws {
        let drop = WorkoutSet(kind: .dropSet, weightKg: 60, reps: 10)
        let summary = try summary([[entry([drop]), entry([heavy], counts: false)]])
        #expect(summary.excludedSessions == [.init(reason: "markedNotCounting", sessions: 1)])
    }

    @Test func changedExecutionIsExcludedOnlyWhenNoStandardSiblingCounts() throws {
        let changed = WorkoutSet(weightKg: 120, reps: 5, differentExecutionStandard: true)
        let result = try summary([[entry([changed])], [entry([changed, heavy])]])
        #expect(result.exposures == 1)
        #expect(result.workingSets == 3)
        #expect(result.excludedSessions == [.init(reason: "differentExecutionStandard", sessions: 1)])
    }

    @Test func omitsTheFieldWhenNothingIsExcluded() throws {
        #expect(try summary([[entry([heavy])]]).excludedSessions == nil)
    }
}
