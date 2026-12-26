import Domain
import Fixtures
import Foundation
import Testing
import WorkoutPresentation

@MainActor
@Suite("Routine sections")
struct RoutineSectionsTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let bench = Exercise(name: "Bench Press", primaryMuscles: [.chest], equipment: .barbell)
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }()

    private var today: CalendarDay { CalendarDay(now, calendar: calendar) }

    private func routine(_ name: String) -> Routine { Routine(name: name, exerciseIDs: [bench.id]) }

    private func done(_ routine: Routine, daysAgo: Int) -> StrengthSession {
        StrengthSession(
            name: routine.name, startedAt: now.addingTimeInterval(-Double(daysAgo) * 86_400),
            endedAt: now.addingTimeInterval(-Double(daysAgo) * 86_400).addingTimeInterval(1_800),
            entries: [ExerciseEntry(exerciseID: bench.id, sets: [WorkoutSet(weightKg: 60, reps: 8)])],
            routineID: routine.id
        )
    }

    private func load(
        routines: [Routine], sessions: [StrengthSession], blocks: [TrainingBlock] = []
    ) async throws -> RoutinesModel {
        let store = TestStore(exercises: [bench], sessions: sessions, routines: routines)
        var profile = AthleteProfile()
        profile.declaredBlocks = blocks
        try await store.save(profile)
        let fixedNow = now
        let model = RoutinesModel(
            routines: store, exercises: store, profiles: store, workouts: store, calendar: calendar,
            clock: { fixedNow }
        )
        await model.load()
        return model
    }

    @Test func aRunningBlockComesFirstThenTheNextBlockThenEverythingElseFolded() async throws {
        let (upperA, lowerA, upperB, lowerB, old) = (
            routine("Upper A"), routine("Lower A"), routine("Upper B"), routine("Lower B"), routine("Old")
        )
        let blocks = [
            TrainingBlock(
                focus: .strength, start: today.adding(days: -9, calendar: calendar), plannedWeeks: 4,
                isDeclared: true, name: "Strength", routineIDs: [upperA.id, lowerA.id]
            ),
            TrainingBlock(
                focus: .hypertrophy, start: today.adding(days: 19, calendar: calendar), plannedWeeks: 6,
                isDeclared: true, name: "Volume", routineIDs: [upperB.id, lowerB.id, upperA.id]
            ),
        ]
        let model = try await load(
            routines: [old, upperA, lowerA, upperB, lowerB],
            sessions: [done(old, daysAgo: 30), done(upperA, daysAgo: 1)], blocks: blocks
        )

        #expect(model.sections.map(\.kind) == [.current, .upcoming, .other])
        let current = model.sections[0]
        #expect(current.title == "This block")
        let interval = expectedBlockInterval(year: 2026, month: 9, from: 19, to: 25, calendar: calendar)
        #expect(current.detail == "Strength · week 2 of 4 · \(interval)")
        #expect(current.rows.map(\.name) == ["Upper A", "Lower A"])
        #expect(current.rows.map(\.badge) == [nil, "Next"])
        #expect(current.rows.map(\.lastDone) == ["Done yesterday", "Not done yet"])
        #expect(!current.startsCollapsed)

        // A routine already in the running block is not repeated under the next one.
        #expect(model.sections[1].title == "Coming up: Volume")
        #expect(model.sections[1].rows.map(\.name) == ["Upper B", "Lower B"])
        #expect(model.sections[1].detail?.hasPrefix("Starts ") == true)

        #expect(model.sections[2].title == "Other routines (1)")
        #expect(model.sections[2].rows.map(\.lastDone) == ["Done 4 weeks ago"])
        #expect(model.sections[2].startsCollapsed)
    }

    @Test func withoutAPlanTheRotationFollowedLatelyIsCurrent() async throws {
        let (push, pull, legs, other) = (routine("Push"), routine("Pull"), routine("Legs"), routine("Arms"))
        let rotation = [push, pull, legs, push, pull, legs]
        let sessions = rotation.enumerated().map { done($1, daysAgo: 12 - 2 * $0) } + [done(other, daysAgo: 20)]
        let model = try await load(routines: [other, legs, pull, push], sessions: sessions)

        #expect(model.sections.map(\.kind) == [.current, .other])
        #expect(model.sections[0].title == "Your rotation")
        #expect(model.sections[0].rows.map(\.name) == ["Push", "Pull", "Legs"])
        #expect(model.sections[0].rows.first?.badge == "Next")
        #expect(model.sections[1].rows.map(\.name) == ["Arms"])
    }

    @Test func withNothingPlannedRecentRoutinesComeFirstAndOldOnesFold() async throws {
        let (recent, fresh, old, older) = (routine("Recent"), routine("Fresh"), routine("Old"), routine("Older"))
        let model = try await load(
            routines: [old, older, recent, fresh],
            sessions: [done(recent, daysAgo: 3), done(old, daysAgo: 50), done(older, daysAgo: 200)]
        )

        #expect(model.sections.map(\.kind) == [.other, .dormant])
        #expect(model.sections[0].title == "Routines")
        #expect(model.sections[0].rows.map(\.name) == ["Fresh", "Recent"])
        #expect(model.sections[0].rows.map(\.lastDone) == ["Not done yet", "Done 3 days ago"])
        #expect(model.sections[1].title == "Not used lately (2)")
        #expect(model.sections[1].rows.map(\.name) == ["Old", "Older"])
        #expect(model.sections[1].rows.map(\.lastDone) == ["Done 7 weeks ago", "Done 6 months ago"])
        #expect(model.sections[1].startsCollapsed)
    }

    @Test func onlyOldRoutinesStayOpen() async throws {
        let old = routine("Old")
        let model = try await load(routines: [old], sessions: [done(old, daysAgo: 90)])
        #expect(model.sections.map(\.kind) == [.dormant])
        #expect(model.sections[0].title == "Routines")
        #expect(!model.sections[0].startsCollapsed)
    }

    @Test func theRunningBlocksOptionalRoutinesAreMarkedOptionalAndShowTheirKind() async throws {
        let (upper, lower) = (routine("Upper"), routine("Lower"))
        let mobility = Routine(name: "Hip mobility", exerciseIDs: [bench.id], kind: .mobility)
        let skill = Routine(name: "Handstand practice", exerciseIDs: [bench.id], kind: .skill)
        let block = TrainingBlock(
            focus: .strength, start: today.adding(days: -2, calendar: calendar), plannedWeeks: 4, isDeclared: true,
            name: "Strength", routineIDs: [upper.id, lower.id], optionalRoutineIDs: [mobility.id, skill.id, upper.id]
        )
        let model = try await load(routines: [upper, lower, mobility, skill], sessions: [], blocks: [block])

        #expect(model.sections.map(\.kind) == [.current])
        let rows = model.sections[0].rows
        #expect(rows.map(\.name) == ["Upper", "Lower", "Hip mobility", "Handstand practice"])
        #expect(rows.map(\.isOptional) == [false, false, true, true])
        #expect(rows.map(\.badge) == ["Next", nil, "Optional", "Optional"])
        #expect(rows.map(\.kindLabel) == [nil, nil, "Mobility", "Skill"])
        #expect(rows[2].caption == "Mobility · Not done yet")
        #expect(rows[0].caption == "Not done yet")
    }

    @Test func aBlockWithOnlyOptionalRoutinesStillListsThem() async throws {
        let mobility = Routine(name: "Hip mobility", exerciseIDs: [bench.id], kind: .mobility)
        let block = TrainingBlock(
            focus: .strength, start: today.adding(days: -2, calendar: calendar), plannedWeeks: 4, isDeclared: true,
            sessionsPerWeek: 0, optionalRoutineIDs: [mobility.id]
        )
        let model = try await load(routines: [mobility], sessions: [], blocks: [block])

        #expect(model.sections.map(\.kind) == [.current])
        #expect(model.sections[0].rows.map(\.isOptional) == [true])
    }

    @Test func aRoutineOptionalInAnotherBlockIsNotMarkedOptional() async throws {
        let mobility = Routine(name: "Hip mobility", exerciseIDs: [bench.id], kind: .mobility)
        let upper = routine("Upper")
        let blocks = [
            TrainingBlock(
                focus: .strength, start: today.adding(days: -2, calendar: calendar), plannedWeeks: 4, isDeclared: true,
                routineIDs: [upper.id]
            ),
            TrainingBlock(
                focus: .strength, start: today.adding(days: 30, calendar: calendar), plannedWeeks: 4, isDeclared: true,
                routineIDs: [upper.id], optionalRoutineIDs: [mobility.id]
            ),
        ]
        let model = try await load(routines: [upper, mobility], sessions: [], blocks: blocks)

        #expect(model.sections.flatMap(\.rows).filter(\.isOptional).isEmpty)
        #expect(model.sections.flatMap(\.rows).first { $0.name == "Hip mobility" }?.kindLabel == "Mobility")
    }

    @Test func deletingARoutineDropsItsEmptySection() async throws {
        let only = routine("Only")
        let model = try await load(routines: [only], sessions: [])
        await model.delete(only.id)
        #expect(model.sections.isEmpty)
    }
}
