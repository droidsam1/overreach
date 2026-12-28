import Analytics
import Domain
import Foundation
import Testing

@Suite("Weekly muscle volume for a lift")
struct WeeklyMuscleVolumeTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        return calendar
    }

    private func day(_ offset: Int) -> Date {
        guard let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 21 + offset, hour: 12)) else {
            preconditionFailure("Invalid fixture date")
        }
        return date
    }

    private func session(_ offset: Int, _ entries: [ExerciseEntry]) -> StrengthSession {
        StrengthSession(name: "Fixture", startedAt: day(offset), endedAt: day(offset).addingTimeInterval(60),
                        entries: entries)
    }

    private let press = Exercise(name: "Press", primaryMuscles: [.chest], secondaryMuscles: [.triceps])
    private let extensionLift = Exercise(name: "Extension", primaryMuscles: [.triceps], secondaryMuscles: [.chest])

    private func entry(_ exercise: Exercise, _ sets: [WorkoutSet]) -> ExerciseEntry {
        ExerciseEntry(exerciseID: exercise.id, sets: sets)
    }

    private func volume(_ sessions: [StrengthSession], target: Exercise? = nil,
                        mapping: [UUID: Exercise]? = nil) -> MuscleBalance.WeeklyMuscleVolume? {
        MuscleBalance.WeeklyMuscleVolume.forLift(
            (target ?? press).id, sessions: sessions,
            exercises: mapping ?? [press.id: press, extensionLift.id: extensionLift],
            now: day(8), calendar: calendar
        )
    }

    @Test func countsRepeatedSessionsAndSecondarySetsWithinTheWeek() throws {
        let working = WorkoutSet()
        let sessions = [
            session(-1, [entry(press, [working])]),
            session(0, [entry(press, [working, WorkoutSet(kind: .warmup)])]),
            session(3, [entry(press, [working]), entry(extensionLift, [working, working])]),
            session(7, [entry(press, [working])]),
            session(10, [entry(press, [working])]),
        ]
        let result = try #require(volume(sessions))
        #expect(result.sets == 3)
        #expect(result.start == calendar.startOfDay(for: day(0)))
        #expect(result.end == calendar.startOfDay(for: day(7)))
    }

    @Test func distinguishesUnknownFromObservedZero() throws {
        let old = session(-1, [entry(press, [WorkoutSet()])])
        #expect(volume([]) == nil)
        #expect(volume([session(1, [entry(press, [WorkoutSet()])])]) == nil)
        #expect(try #require(volume([old])).sets == 0)
        let unmapped = ExerciseEntry(exerciseID: UUID(), sets: [WorkoutSet()])
        #expect(volume([old, session(1, [unmapped])]) == nil)
        let ambiguous = Exercise(name: "Combined", primaryMuscles: [.chest, .triceps])
        #expect(volume([old], target: ambiguous, mapping: [ambiguous.id: ambiguous]) == nil)
    }

    @Test func usesEffectiveSetThresholdAndCountsUnratedSets() throws {
        let old = session(-1, [entry(press, [WorkoutSet()])])
        let sets = [WorkoutSet(rpe: 5), WorkoutSet(rpe: 6), WorkoutSet(), WorkoutSet(kind: .warmup)]
        #expect(try #require(volume([old, session(1, [entry(press, sets)])])).sets == 2)
    }

    @Test func includesFirstHourBeforeMidnightDaylightSavingTransition() throws {
        var local = Calendar(identifier: .gregorian)
        local.timeZone = try #require(TimeZone(identifier: "America/Sao_Paulo"))
        local.firstWeekday = 1
        let now = try #require(local.date(from: DateComponents(year: 2018, month: 11, day: 5, hour: 12)))
        let start = try #require(local.date(from: DateComponents(year: 2018, month: 10, day: 28)))
        let early = start.addingTimeInterval(30 * 60)
        let old = StrengthSession(name: "Earlier", startedAt: start.addingTimeInterval(-3600),
                                  endedAt: start.addingTimeInterval(-3540), entries: [entry(press, [WorkoutSet()])])
        let session = StrengthSession(name: "Early", startedAt: early, endedAt: early.addingTimeInterval(60),
                                      entries: [entry(press, [WorkoutSet()])])
        let result = try #require(MuscleBalance.WeeklyMuscleVolume.forLift(
            press.id, sessions: [old, session], exercises: [press.id: press], now: now, calendar: local
        ))
        #expect(result.start == start)
        #expect(result.sets == 1)
    }
}
