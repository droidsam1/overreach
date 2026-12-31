import Analytics
import Domain
import Foundation
import Testing

struct MuscleSetPreviewTests {
    private let squat = Exercise(name: "Split squat", primaryMuscles: [.quadriceps],
                                 secondaryMuscles: [.glutes], movementPattern: .squat, progressionProfile: .unilateral)
    private let hinge = Exercise(name: "Hinge", primaryMuscles: [.hamstrings],
                                 movementPattern: .hinge, progressionProfile: .deadlift)

    private struct Options {
        var sets = 3
        var profile = ExerciseProgressionProfile.unilateral
        var future = false
        var emptyAdjacent = false
        var adjacentSets = 2
        var maintenance = false
    }

    private func evaluate(
        _ signals: [MuscleSetPreview.Signal], cap: Double = 20, comparable: Bool = true,
        legConflict: Bool? = false, options: Options = Options()
    ) -> MuscleSetPreview.Result {
        var target = squat
        target.progressionProfile = options.profile
        let first = Routine(name: "Squat", exerciseIDs: [squat.id], prescriptions: [
            .init(exerciseID: squat.id, scheme: .linearLoad(sets: options.sets, reps: 8, targetRPE: 8)),
        ])
        let adjacentIDs = options.emptyAdjacent ? [] : [hinge.id]
        let second = Routine(name: "Hinge", exerciseIDs: adjacentIDs, prescriptions: [
            .init(exerciseID: hinge.id, scheme: .linearLoad(sets: options.adjacentSets, reps: 8, targetRPE: 8)),
        ])
        let block = TrainingBlock(focus: .hypertrophy, start: CalendarDay(year: 2026, month: 12, day: 1),
                                  plannedWeeks: 4, isDeclared: true, routineIDs: [first.id, second.id],
                                  sessionsPerWeek: 2)
        return MuscleSetPreview.evaluate(
            plan: .init(block: block, routines: [first, second],
                        exercises: [target.id: target, hinge.id: hinge], settings: [:],
                        maintenance: options.maintenance ? .init(
                            start: block.start, end: block.start, review: block.start, priority: .running,
                            exerciseIDs: [target.id], muscleGroups: [.quadriceps],
                            doses: [.init(routineID: first.id, exerciseID: target.id, originalSets: 3, sets: 2)]
                        ) : nil),
            weeks: 1...4, nomination: (first.id, squat.id),
            evidence: .init(observations: signals.enumerated().map { index, signal in
                let date = CalendarDay(year: 2026, month: options.future ? 12 : 11, day: index + 1)
                return .init(exerciseID: squat.id, date: date,
                      signal: signal, comparable: comparable)
            }, prioritized: true, ceilings: [.quadriceps: cap, .glutes: cap], conflictingLegWork: legConflict)
        )
    }

    @Test func increaseCountsEachMappingOnceAndPreservesAdjacentWork() throws {
        guard case let .preview(choice, weeks) = evaluate([.stalled, .stalled]) else {
            Issue.record("Expected a preview")
            return
        }
        #expect(choice == .increase)
        #expect(choice.reason == .prioritizedStall)
        #expect(choice.evidence.level == .heuristic)
        #expect(choice.evidence.key == "muscle-set-preview")
        #expect(weeks.count == 4)
        let week = try #require(weeks.first)
        #expect(week.before.directSets[.quadriceps] == 3)
        #expect(week.after.directSets[.quadriceps] == 4)
        #expect(week.after.fractionalSets[.glutes] == 2)
        #expect(week.after.directSets[.hamstrings] == 2)
        #expect(week.legSetsAfter == week.legSetsBefore + 1.5)
    }

    @Test func poorToleranceReducesAndProgressKeeps() {
        guard case let .preview(decrease, weeks) = evaluate([.poorTolerance, .poorTolerance]),
              case let .preview(keep, unchanged) = evaluate([.progressing, .progressing]) else {
            Issue.record("Expected previews")
            return
        }
        #expect(decrease == .decrease)
        #expect(decrease.reason == .repeatedPoorTolerance)
        #expect(keep.reason == .ongoingProgress)
        #expect(weeks.first?.after.directSets[.quadriceps] == 2)
        #expect(keep == .keep)
        #expect(unchanged.first?.before == unchanged.first?.after)
    }

    @Test func rejectsUnsupportedAndOutOfBoundsPlans() {
        let cases: [Options] = [
            .init(sets: 20), .init(sets: Int.max), .init(profile: .conditioning),
            .init(future: true), .init(emptyAdjacent: true), .init(maintenance: true),
            .init(adjacentSets: Int.max),
        ]
        for options in cases {
            guard case .unavailable = evaluate([.stalled, .stalled], options: options) else {
                Issue.record("Expected unsupported plan to abstain")
                continue
            }
        }
        guard case .unavailable = evaluate([.poorTolerance, .poorTolerance], options: .init(sets: 1)) else {
            Issue.record("Cannot reduce to zero sets")
            return
        }
    }

    @Test func abstainsForConfoundsMissingCoverageAndCaps() {
        for result in [
            evaluate([.stalled]), evaluate([.stalled, .stalled], cap: 3),
            evaluate([.progressing, .progressing], cap: 1),
            evaluate([.poorTolerance, .poorTolerance], cap: 1),
            evaluate([.stalled, .stalled], comparable: false),
            evaluate([.stalled, .stalled], legConflict: nil),
            evaluate([.stalled, .stalled], legConflict: true),
        ] {
            guard case .unavailable = result else {
                Issue.record("Expected unavailable")
                continue
            }
        }
    }
}
