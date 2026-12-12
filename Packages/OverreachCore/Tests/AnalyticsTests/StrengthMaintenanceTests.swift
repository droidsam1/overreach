import Analytics
import Domain
import Foundation
import Testing

@Suite("Strength maintenance")
struct StrengthMaintenanceTests {
    private static let start = CalendarDay(year: 2026, month: 12, day: 11)
    private let press = Exercise(
        name: "Press", primaryMuscles: [.chest], secondaryMuscles: [.triceps], movementPattern: .horizontalPush
    )

    @Test(arguments: [1: 1, 3: 2, 4: 2])
    func exampleUsesRoundedUpHalf(original: Int, expected: Int) {
        let routine = routine(for: press, sets: original)
        let preview = StrengthMaintenance.preview(routines: [routine], settings: [:], exerciseIDs: [press.id])
        let dose = StrengthMaintenanceDose(
            routineID: routine.id, exerciseID: press.id, originalSets: original, sets: expected
        )
        #expect(preview.doses == [dose])
        #expect(preview.reasons == [.roundedUpHalf])
        #expect(preview.reasons.map(\.evidence) == [StrengthMaintenance.evidence])
    }

    @Test func previewOmitsAnUnconfiguredExercise() {
        let routine = Routine(name: "Strength", exerciseIDs: [press.id])
        let preview = StrengthMaintenance.preview(routines: [routine], settings: [:], exerciseIDs: [press.id])
        #expect(preview.doses.isEmpty)
        #expect(preview.reasons.isEmpty)
    }

    @Test func customDoseAppliesOnlyAcrossInclusiveDatesAndNeverExceedsOriginal() {
        let routine = routine(for: press, sets: 4)
        var intent = intent(for: routine, sets: 3)
        func cap(on day: CalendarDay) -> Int? {
            StrengthMaintenance.setsCap(intent: intent, day: day, routineID: routine.id, exerciseID: press.id)
        }
        #expect(cap(on: intent.start.adding(days: -1)) == nil)
        #expect(cap(on: intent.start) == 3)
        #expect(cap(on: intent.end) == 3)
        #expect(cap(on: intent.end.adding(days: 1)) == nil)
        intent.doses[0].sets = 5
        #expect(cap(on: intent.start) == nil)
        intent.doses[0].sets = 3
        intent.review = intent.end.adding(days: 1)
        #expect(cap(on: intent.start) == nil)
    }

    @Test func scopeRequiresEveryMappedRoutineOccurrence() {
        let first = routine(for: press, sets: 4)
        let second = routine(for: press, sets: 3)
        let doses = intent(for: first, sets: 2).doses
        let exercises = [press.id: press]
        #expect(StrengthMaintenance.scopedMuscles(doses: doses, routines: [first], exercises: exercises)
            == [.chest, .triceps])
        #expect(StrengthMaintenance.scopedMuscles(doses: doses, routines: [first, second], exercises: exercises)
            .isEmpty)
        #expect(StrengthMaintenance.scopedMuscles(doses: doses, routines: [first], exercises: [:]).isEmpty)
    }

    @Test func planCapsScopedWorkAndPreservesAbsenceAndPullingFindings() throws {
        let routine = routine(for: press, sets: 4)
        let intent = intent(for: routine, sets: 2)
        let profile = AthleteProfile(strengthMaintenance: intent)
        let exercises = [press.id: press]
        let block = TrainingBlock(
            focus: .hypertrophy, start: intent.start.adding(days: -7), isDeclared: true, routineIDs: [routine.id]
        )
        let volume = try #require(MuscleBalance.projection(
            block: block, routines: [routine], exercises: exercises, exerciseSettings: [:],
            maintenance: intent, evaluationDay: intent.start
        ))
        #expect(volume.sessions.first?.directSets[.chest] == 2)
        #expect(volume.weekly.workingSets == 2)
        let findings = MuscleBalance.findings(
            plan: block, routines: [routine], exercises: exercises, exerciseSettings: [:], profile: profile,
            evaluationDay: intent.start
        )
        #expect(!findings.contains { $0.rule == .lowVolume && $0.muscle == .triceps })
        #expect(findings.contains { $0.rule == .noDirectWork && $0.muscle == .triceps })
        #expect(findings.contains { $0.rule == .emptyRegion && $0.region == .lower })
        #expect(findings.contains { $0.rule == .missingPullPattern && $0.pattern == .horizontalPull })

        let after = MuscleBalance.findings(
            plan: block, routines: [routine], exercises: exercises, exerciseSettings: [:], profile: profile,
            evaluationDay: intent.end.adding(days: 1)
        )
        #expect(after.contains { $0.rule == .lowVolume && $0.muscle == .triceps })
    }

    @Test func historyRetainsOutOfScopeAndReentryFindings() {
        let routine = routine(for: press, sets: 4)
        let intent = intent(for: routine, sets: 2)
        let profile = AthleteProfile(strengthMaintenance: intent)
        let started = intent.end.startDate()
        let other = Exercise(name: "Other press", primaryMuscles: [.chest])
        let exercises = [press.id: press, other.id: other]
        var session = StrengthSession(
            name: "Strength", startedAt: started, endedAt: started.addingTimeInterval(3_600),
            entries: [.init(exerciseID: press.id, sets: [.init(reps: 8)])]
        )
        let before = started.addingTimeInterval(7_200)
        let after = intent.end.adding(days: 1).startDate()
        func hasChestShortfall(on day: Date) -> Bool {
            MuscleBalance.findings(history: [session], exercises: exercises, profile: profile, now: day)
                .contains { $0.rule == .lowVolume && $0.muscle == .chest }
        }
        #expect(!hasChestShortfall(on: before))
        #expect(hasChestShortfall(on: after))
        session.entries.append(.init(exerciseID: other.id, sets: [.init(reps: 8)]))
        #expect(hasChestShortfall(on: before))
        #expect(MuscleBalance.findings(history: [], exercises: [:], profile: profile, now: before).isEmpty)
    }

    private func routine(for exercise: Exercise, sets: Int) -> Routine {
        Routine(name: "Strength", exerciseIDs: [exercise.id], prescriptions: [
            .init(exerciseID: exercise.id, scheme: .linearLoad(sets: sets, reps: 8, targetRPE: 7)),
        ])
    }

    private func intent(for routine: Routine, sets: Int) -> StrengthMaintenanceIntent {
        .init(
            start: Self.start, end: Self.start.adding(days: 6), review: Self.start.adding(days: 4),
            priority: .running, exerciseIDs: [press.id], muscleGroups: [.chest, .triceps],
            doses: [.init(routineID: routine.id, exerciseID: press.id, originalSets: 4, sets: sets)]
        )
    }
}
