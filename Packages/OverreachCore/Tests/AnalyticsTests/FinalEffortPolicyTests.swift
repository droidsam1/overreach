@testable import Analytics
import Domain
import Foundation
import Testing

struct FinalEffortPolicyTests {
    @Test func unavailableEstimateCannotIncreaseRepsAtTheSameLoad() {
        let history = [ExerciseExposure(date: .distantPast, sets: [WorkoutSet(weightKg: 100, reps: 13, rpe: 8)])]
        let scheme = ProgressionScheme.repCycle(sets: 1, repBlocks: [20, 13], targetRPE: 8)
        let settings = ProgressionSettings(scheme: scheme, incrementKg: 2.5)
        let target = ProgressionTargets.next(history: history, settings: settings)
        #expect(target.sets.first?.reps == 13)
        #expect(target.reasons.contains(.repeatWithoutUsableEstimate))
    }

    @Test func partialLatestCapsOlderDecisionAtItsOwnLoad() {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell,
                                progressionProfile: .primary)
        let settings = ProgressionSettings(scheme: .linearLoad(sets: 3, reps: 5, targetRPE: 8), incrementKg: 2.5)
        let dose = RoutineSessionDose.plannedWeek(1, .init(week: 1, rpeOffset: 2))
        for (oldLoad, newLoad) in [(100.0, 80.0), (80.0, 100.0)] {
            let oldSets = (0..<3).map { _ in WorkoutSet(weightKg: oldLoad, reps: 5) }
            let older = StrengthSession(name: "Push", startedAt: .distantPast, entries: [
                ExerciseEntry(exerciseID: exercise.id, sets: oldSets),
            ])
            let partial = StrengthSession(name: "Push", startedAt: .distantFuture, entries: [
                ExerciseEntry(exerciseID: exercise.id, sets: [
                    WorkoutSet(weightKg: newLoad, reps: 5), WorkoutSet(weightKg: newLoad, reps: 5),
                    WorkoutSet(weightKg: newLoad, reps: 5, differentExecutionStandard: true),
                ]),
            ])
            let history = ExerciseExposure.history(of: exercise.id, in: [older, partial])
            let direct = ProgressionTargets.next(history: history, settings: settings)
            #expect(direct.sets.allSatisfy { ($0.weightKg ?? 0) <= min(oldLoad, newLoad) })
            for adjustment in [RoutineSessionDose.original, dose] {
                let target = RoutineExerciseTargets.resolve(exercise, sessions: [older, partial], stored: settings,
                    context: .init(routine: nil, dose: adjustment)).target
                #expect(target.sets.allSatisfy { ($0.weightKg ?? 0) <= min(oldLoad, newLoad) })
            }
        }
    }

    @Test func nonmodalUnratedAndPartialLinearWorkCannotAuthorizeWeeklyLoad() {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell,
                                progressionProfile: .primary)
        let settings = ProgressionSettings(scheme: .linearLoad(sets: 3, reps: 5, targetRPE: 8), incrementKg: 2.5)
        let dose = RoutineSessionDose.plannedWeek(1, .init(week: 1, rpeOffset: 2))
        let mixed = StrengthSession(name: "Push", startedAt: .distantPast, entries: [
            ExerciseEntry(exerciseID: exercise.id, sets: [
                WorkoutSet(weightKg: 100, reps: 5, rpe: 8), WorkoutSet(weightKg: 100, reps: 5, rpe: 8),
                WorkoutSet(weightKg: 85, reps: 5, rpe: nil),
            ]),
        ])
        let partial = StrengthSession(name: "Push", startedAt: .distantFuture, entries: [
            ExerciseEntry(exerciseID: exercise.id, sets: [
                WorkoutSet(weightKg: 100, reps: 5, rpe: 8),
                WorkoutSet(weightKg: 100, reps: 5, rpe: 8, differentExecutionStandard: true),
            ]),
        ])
        for history in [[mixed], [partial], [mixed, partial]] {
            let base = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: settings,
                                                      context: .init(routine: nil)).target
            let adjusted = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: settings,
                                                          context: .init(routine: nil, dose: dose)).target
            for (index, set) in adjusted.sets.enumerated() {
                let limit = base.sets[min(index, base.sets.count - 1)].weightKg ?? 0
                #expect((set.weightKg ?? 0) <= limit)
            }
        }
    }

    private func session(_ exercise: Exercise, reps: Int, ratings: [Double?], day: Int) -> StrengthSession {
        StrengthSession(name: "Fixture", startedAt: Date(timeIntervalSince1970: Double(day) * 86_400), entries: [
            ExerciseEntry(exerciseID: exercise.id, sets: ratings.map {
                WorkoutSet(weightKg: 100, reps: reps, rpe: $0)
            }),
        ])
    }

    @Test func excludedEquipmentNeverChangesTheFinalLoadOrItsHold() {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell,
                                progressionProfile: .primary)
        let normal = [session(exercise, reps: 4, ratings: [8, 8, 8, nil], day: 1)]
        let settings = ProgressionSettings(scheme: .rpeBased(sets: 4, reps: 4, targetRPE: 8), incrementKg: 2.5)
        let dose = RoutineSessionDose.plannedWeek(1, .init(week: 1, rpeOffset: 1))
        let context = RoutineExerciseTargets.Context(routine: nil, dose: dose, maximumRPE: nil)
        let expected = RoutineExerciseTargets.resolve(exercise, sessions: normal, stored: settings, context: context)
        for weight in [50.0, 150.0] {
            var excluded = StrengthSession(name: "Fixture", startedAt: .distantFuture, entries: [
                ExerciseEntry(exerciseID: exercise.id, sets: [WorkoutSet(weightKg: weight, reps: 4, rpe: 8)]),
            ])
            excluded.entries[0].equipmentAdjustedTarget = .init(sets: [], unavailableSetIndices: [],
                                                               differentEquipment: true)
            let result = RoutineExerciseTargets.resolve(exercise, sessions: normal + [excluded], stored: settings,
                                                        context: context)
            #expect(result.target == expected.target)
            #expect(result.target.sets.allSatisfy { $0.weightKg == 100 })
            #expect(result.target.reasons.contains(.repeatWithoutEffort))
        }
    }

    @Test func finalDoseCapsEachOriginalSetIncludingRepeatedExtras() {
        let exposure = ExerciseExposure(date: .distantPast, sets: [
            WorkoutSet(weightKg: 100, reps: 5, rpe: nil),
            WorkoutSet(weightKg: 85, reps: 8, rpe: nil),
        ])
        for assisted in [false, true] {
            let base = ExerciseTarget(sets: [.init(weightKg: 100, reps: 5, targetRPE: 8),
                                             .init(weightKg: 85, reps: 8, targetRPE: 8)],
                                      reasons: [.repeatWithoutEffort])
            let weights = assisted ? [95.0, 80, 80] : [105.0, 90, 90]
            let adjusted = ExerciseTarget(sets: weights.map { .init(weightKg: $0, reps: 5, targetRPE: 9) },
                                          reasons: base.reasons)
            let held = AutomaticEffortPolicy.checkingFinalLoad(
                adjusted, base: base, latest: exposure, scheme: .linearLoad(sets: 2, reps: 5, targetRPE: 8),
                assisted: assisted
            )
            #expect(held.sets.map(\.weightKg) == [100, 85, 85])
            let unchanged = AutomaticEffortPolicy.checkingFinalLoad(
                base, base: base, latest: exposure, scheme: .linearLoad(sets: 2, reps: 5, targetRPE: 8),
                assisted: assisted
            )
            #expect(unchanged == base)
        }
    }

    @Test func weeklyScalingChecksTheNonmodalSourceSet() {
        let exercise = Exercise(name: "Curl", primaryMuscles: [.biceps], equipment: .barbell,
                                progressionProfile: .isolation)
        let history = [StrengthSession(name: "Push", startedAt: .distantPast, entries: [
            ExerciseEntry(exerciseID: exercise.id, sets: [
                WorkoutSet(weightKg: 100, reps: 8, rpe: 8),
                WorkoutSet(weightKg: 100, reps: 8, rpe: 8),
                WorkoutSet(weightKg: 85, reps: 8, rpe: nil),
            ]),
        ])]
        let normal = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: nil,
                                                    context: .init(routine: nil)).target
        for offset in [-1.0, 1.0] {
            let dose = RoutineSessionDose.plannedWeek(1, .init(week: 1, rpeOffset: offset))
            let adjusted = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: nil,
                                                          context: .init(routine: nil, dose: dose)).target
            let baseline = try? #require(normal.sets.last?.weightKg)
            let final = adjusted.sets.last?.weightKg ?? 0
            #expect(final <= (baseline ?? 0))
            if offset > 0 { #expect(adjusted.reasons.contains(.repeatWithoutEffort)) }
            if offset < 0 { #expect(final < (baseline ?? 0)) }
        }
    }

    @Test func weeklyDosePreservesMissAndOversizedJumpDecisions() {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell,
                                progressionProfile: .primary)
        let settings = ProgressionSettings(scheme: .linearLoad(sets: 3, reps: 5, targetRPE: 8), incrementKg: 10)
        for reps in [[5, 5, 4], [5, 5, 5]] {
            let history = [StrengthSession(name: "Push", startedAt: .distantPast, entries: [
                ExerciseEntry(exerciseID: exercise.id, sets: reps.map { WorkoutSet(weightKg: 100, reps: $0, rpe: 8) }),
            ])]
            var configured = settings
            configured.requiresLoggedEffort = true
            let dose = RoutineSessionDose.plannedWeek(1, .init(week: 1, rpeOffset: 2))
            let base = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: configured,
                                                     context: .init(routine: nil)).target
            let adjusted = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: configured,
                                                         context: .init(routine: nil, dose: dose)).target
            #expect(adjusted.sets.allSatisfy { ($0.weightKg ?? 0) <= 100 })
            #expect(adjusted.reasons.contains { base.reasons.contains($0) })
        }
    }

    @Test func partialLatestCannotSupplyEffortForAnOlderDecision() {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell,
                                progressionProfile: .primary)
        let older = StrengthSession(name: "Push", startedAt: .distantPast, entries: [
            ExerciseEntry(exerciseID: exercise.id, sets: (0..<3).map { _ in WorkoutSet(weightKg: 100, reps: 5) }),
        ])
        let partial = StrengthSession(name: "Push", startedAt: .distantFuture, entries: [
            ExerciseEntry(exerciseID: exercise.id, sets: [
                WorkoutSet(weightKg: 100, reps: 5, rpe: 8), WorkoutSet(weightKg: 100, reps: 5, rpe: 8),
                WorkoutSet(weightKg: 100, reps: 5, rpe: 8, differentExecutionStandard: true),
            ]),
        ])
        let settings = ProgressionSettings(scheme: .linearLoad(sets: 3, reps: 5, targetRPE: 8), incrementKg: 2.5)
        let dose = RoutineSessionDose.plannedWeek(1, .init(week: 1, rpeOffset: 1))
        let history = ExerciseExposure.history(of: exercise.id, in: [older, partial])
        let direct = ProgressionTargets.next(history: history, settings: settings)
        let adjusted = RoutineExerciseTargets.resolve(exercise, sessions: [older, partial], stored: settings,
                                                      context: .init(routine: nil, dose: dose)).target
        #expect(direct.sets.allSatisfy { ($0.weightKg ?? 0) <= 100 })
        #expect(adjusted.sets.allSatisfy { ($0.weightKg ?? 0) <= 100 })
        #expect(adjusted.reasons.contains(.repeatWithoutEffort))
    }

    @Test func estimateRatingDistinguishesLowFromMissing() {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell,
                                progressionProfile: .primary)
        let settings = ProgressionSettings(scheme: .rpeBased(sets: 3, reps: 4, targetRPE: 8), incrementKg: 2.5)
        for (rating, reason) in [(Optional(5.0), Optional(ProgressionReason.repeatWithLowRPE)),
                                 (6.0, nil), (nil, .repeatWithoutEffort)] {
            let latest = session(exercise, reps: 6, ratings: [8, 8, rating], day: 1)
            let history = ExerciseExposure.history(of: exercise.id, in: [latest])
            let target = ProgressionTargets.next(history: history, settings: settings)
            if let reason {
                #expect(target.reasons.contains(reason))
            } else {
                #expect((target.sets.first?.weightKg ?? 0) > 100)
            }
        }
    }

    @Test func directReportAndRoutineShareEffortTolerance() {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell,
                                progressionProfile: .primary)
        for scheme in [ProgressionScheme.rpeBased(sets: 4, reps: 4, targetRPE: 8),
                       .repCycle(sets: 4, repBlocks: [6, 4], targetRPE: 8)] {
            let settings = ProgressionSettings(scheme: scheme, incrementKg: 2.5)
            for final in [8.5, 10.0] {
                let latest = session(exercise, reps: 6, ratings: [8, 8, 8, final], day: 1)
                let exposure = ExerciseExposure.history(of: exercise.id, in: [latest])
                let direct = ProgressionTargets.next(history: exposure, settings: settings)
                let routine = RoutineExerciseTargets.resolve(exercise, sessions: [latest], stored: settings,
                                                             context: .init(routine: nil)).target
                let review = SessionReviewer.review(latest, history: [], exercises: [exercise],
                                                    settings: [exercise.id: settings])
                #expect(direct == routine)
                #expect(review.exercises.first?.nextTarget == direct)
                if final == 10 {
                    #expect(direct.sets.allSatisfy { ($0.weightKg ?? 0) <= 100 })
                    #expect(direct.reasons.contains(.repeatAfterHighEffort))
                } else {
                    #expect((direct.sets.first?.weightKg ?? 0) > 100)
                }
            }
        }
    }
}
