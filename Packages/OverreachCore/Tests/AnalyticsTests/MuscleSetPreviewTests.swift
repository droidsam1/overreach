import Analytics
import Domain
import Foundation
import Testing

struct MuscleSetPreviewTests {
    private let squat = Exercise(name: "Split squat", primaryMuscles: [.quadriceps],
                                 secondaryMuscles: [.glutes], movementPattern: .squat)
    private let hinge = Exercise(name: "Hinge", primaryMuscles: [.hamstrings], movementPattern: .hinge)

    private func evaluate(
        _ signals: [MuscleSetPreview.Signal], cap: Double = 20, comparable: Bool = true,
        legConflict: Bool? = false
    ) -> MuscleSetPreview.Result {
        let first = Routine(name: "Squat", exerciseIDs: [squat.id], prescriptions: [
            .init(exerciseID: squat.id, scheme: .linearLoad(sets: 3, reps: 8, targetRPE: 8)),
        ])
        let second = Routine(name: "Hinge", exerciseIDs: [hinge.id], prescriptions: [
            .init(exerciseID: hinge.id, scheme: .linearLoad(sets: 2, reps: 8, targetRPE: 8)),
        ])
        let block = TrainingBlock(focus: .hypertrophy, start: CalendarDay(year: 2026, month: 12, day: 1),
                                  plannedWeeks: 4, isDeclared: true, routineIDs: [first.id, second.id],
                                  sessionsPerWeek: 2)
        return MuscleSetPreview.evaluate(
            plan: .init(block: block, routines: [first, second],
                        exercises: [squat.id: squat, hinge.id: hinge], settings: [:]),
            weeks: 1...4, nomination: (first.id, squat.id),
            evidence: .init(observations: signals.enumerated().map { index, signal in
                .init(exerciseID: squat.id, date: CalendarDay(year: 2026, month: 11, day: index + 1),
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
        #expect(weeks.first?.after.directSets[.quadriceps] == 2)
        #expect(keep == .keep)
        #expect(unchanged.first?.before == unchanged.first?.after)
    }

    @Test func abstainsForConfoundsMissingCoverageAndCaps() {
        for result in [
            evaluate([.stalled]), evaluate([.stalled, .stalled], cap: 3),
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
