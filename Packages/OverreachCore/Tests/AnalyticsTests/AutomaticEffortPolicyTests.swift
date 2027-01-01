@testable import Analytics
import Domain
import Foundation
import Testing

struct AutomaticEffortPolicyTests {
    private func session(_ exercise: Exercise, reps: Int, ratings: [Double?], day: Int) -> StrengthSession {
        StrengthSession(name: "Fixture", startedAt: Date(timeIntervalSince1970: Double(day) * 86_400), entries: [
            ExerciseEntry(exerciseID: exercise.id, sets: ratings.map {
                WorkoutSet(weightKg: 100, reps: reps, rpe: $0)
            }),
        ])
    }

    @Test func primaryAndIsolationKeepTheirOwnDefaults() throws {
        let primary = try #require(ExerciseCatalog.builtIn.first { $0.name == "Squat (Barbell)" })
        let isolation = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bicep Curl (Barbell)" })
        let heavy = RoutineExerciseTargets.resolve(primary, sessions: [], stored: nil,
                                                    context: .init(routine: nil, focus: .strength))
        let small = RoutineExerciseTargets.resolve(isolation, sessions: [], stored: nil,
                                                    context: .init(routine: nil, focus: .hypertrophy))
        #expect(heavy.target.sets.count == 4)
        #expect(heavy.target.sets.map(\.reps) == [4, 4, 4, 4])
        #expect(small.target.sets.map(\.reps) == [8, 8, 8])
        #expect((heavy.target.sets + small.target.sets).allSatisfy { $0.targetRPE == 8 })
    }

    @Test func sparseRatingsCannotBorrowConfidenceFromAnEarlierSession() {
        let exercise = Exercise(name: "Primary", primaryMuscles: [.chest], equipment: .barbell,
                                progressionProfile: .primary)
        let prior = session(exercise, reps: 8, ratings: [8, 8, 8, 8], day: 1)
        let sparse = session(exercise, reps: 6, ratings: [8, 8, 8, nil], day: 2)
        let low = session(exercise, reps: 6, ratings: [8, 8, 8, 5], day: 2)
        let reliable = session(exercise, reps: 6, ratings: [8, 8, 8, 8], day: 2)
        let context = RoutineExerciseTargets.Context(routine: nil, focus: .strength)
        for last in [sparse, low] {
            let target = RoutineExerciseTargets.resolve(
                exercise, sessions: [prior, last], stored: nil, context: context
            )
            #expect(target.target.sets.allSatisfy { ($0.weightKg ?? 0) <= 100 })
            #expect(target.target.reasons.contains(last == low ? .repeatWithLowRPE : .repeatWithoutEffort))
        }
        let target = RoutineExerciseTargets.resolve(
            exercise, sessions: [prior, reliable], stored: nil, context: context
        )
        #expect((target.target.sets.first?.weightKg ?? 0) > 100)
    }

    @Test func firstEasySetDoesNotAuthorizeFailureOnTheFinalSet() {
        let exercise = Exercise(name: "Curl", primaryMuscles: [.biceps], equipment: .barbell,
                                progressionProfile: .isolation)
        let sets = [
            WorkoutSet(weightKg: 100, reps: 15, rpe: 7),
            WorkoutSet(weightKg: 100, reps: 15, rpe: 8),
            WorkoutSet(kind: .failure, weightKg: 100, reps: 15, rpe: 10),
        ]
        let history = [StrengthSession(name: "Fixture", startedAt: .distantPast, entries: [
            ExerciseEntry(exerciseID: exercise.id, sets: sets),
        ])]
        let target = RoutineExerciseTargets.resolve(exercise, sessions: history,
                                                    stored: .init(scheme: .doubleProgression(
                                                        sets: 3, minReps: 8, maxReps: 15, targetRPE: 8
                                                    ), incrementKg: 2.5),
                                                    context: .init(routine: nil, focus: .hypertrophy)).target
        #expect(target.sets.count == 3)
        #expect(target.sets.allSatisfy { ($0.weightKg ?? 0) <= 100 && $0.targetRPE == 8 })
        #expect(target.sets.last?.reps == 15)
        #expect(target.reasons.contains(.repeatAfterHighEffort))
    }

    @Test func mixedLoadsCannotSupplyConfidenceForAnIncrease() {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell,
                                progressionProfile: .primary)
        let sets = [
            WorkoutSet(weightKg: 100, reps: 6, rpe: 8),
            WorkoutSet(weightKg: 100, reps: 6, rpe: 8),
            WorkoutSet(weightKg: 95, reps: 6, rpe: nil),
        ]
        let history = [StrengthSession(name: "Fixture", startedAt: .distantPast, entries: [
            ExerciseEntry(exerciseID: exercise.id, sets: sets),
        ])]
        let settings = ProgressionSettings(scheme: .rpeBased(sets: 4, reps: 4, targetRPE: 8), incrementKg: 2.5)
        let target = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: settings,
                                                    context: .init(routine: nil)).target
        #expect(target.sets.count == 4)
        #expect(target.sets.allSatisfy { ($0.weightKg ?? 0) <= 100 && $0.reps == 4 })
        #expect(target.reasons.contains(.repeatWithoutComparableSets))
    }

    @Test func latestEstimateStopsAtTwelveReps() {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell,
                                progressionProfile: .primary)
        let prior = session(exercise, reps: 12, ratings: [8, 8, 8], day: 1)
        let settings = ProgressionSettings(scheme: .rpeBased(sets: 3, reps: 4, targetRPE: 8), incrementKg: 2.5)
        for reps in [12, 13] {
            let last = StrengthSession(name: "Fixture", startedAt: .distantFuture, entries: [
                ExerciseEntry(exerciseID: exercise.id, sets: (0..<3).map { _ in
                    WorkoutSet(weightKg: 60, reps: reps, rpe: 8)
                }),
            ])
            let target = RoutineExerciseTargets.resolve(exercise, sessions: [prior, last], stored: settings,
                                                        context: .init(routine: nil)).target
            if reps == 12 {
                #expect((target.sets.first?.weightKg ?? 0) > 60)
            } else {
                #expect(target.sets.allSatisfy { $0.weightKg == 60 && $0.reps == 4 })
                #expect(target.reasons == [.repeatWithoutUsableEstimate])
            }
        }
    }

    @Test func failurePreservesTheRequestedPrescription() {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell,
                                progressionProfile: .primary)
        let sets = [
            WorkoutSet(weightKg: 100, reps: 6, rpe: 8),
            WorkoutSet(weightKg: 100, reps: 6, rpe: 8),
            WorkoutSet(kind: .failure, weightKg: 100, reps: 6, rpe: 10),
        ]
        let history = [StrengthSession(name: "Fixture", startedAt: .distantPast, entries: [
            ExerciseEntry(exerciseID: exercise.id, sets: sets),
        ])]
        let settings = ProgressionSettings(scheme: .rpeBased(sets: 4, reps: 4, targetRPE: 8), incrementKg: 2.5)
        let target = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: settings,
                                                    context: .init(routine: nil)).target
        #expect(target.sets.count == 4)
        #expect(target.sets.allSatisfy { ($0.weightKg ?? 0) <= 100 && $0.reps == 4 })
        #expect(target.reasons.contains(.repeatAfterHighEffort))
    }

    @Test func zeroModalLoadCannotBorrowWeightedSetConfidence() {
        let exercise = Exercise(name: "Pull-up", primaryMuscles: [.back], equipment: .bodyweight,
                                progressionProfile: .bodyweightStrength)
        for scheme in [ProgressionScheme.rpeBased(sets: 3, reps: 4, targetRPE: 8),
                       .repCycle(sets: 3, repBlocks: [6, 4], targetRPE: 8)] {
            for final in [WorkoutSet(weightKg: 0, reps: 6, rpe: nil),
                          WorkoutSet(kind: .failure, weightKg: 0, reps: 6, rpe: 10)] {
                let sets = [WorkoutSet(weightKg: 20, reps: 6, rpe: 8),
                            WorkoutSet(weightKg: 0, reps: 6, rpe: 8), final]
                let history = [StrengthSession(name: "Fixture", startedAt: .distantPast, entries: [
                    ExerciseEntry(exerciseID: exercise.id, sets: sets),
                ])]
                let settings = ProgressionSettings(scheme: scheme, incrementKg: 2.5)
                let target = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: settings,
                                                            context: .init(routine: nil)).target
                #expect(target.sets.allSatisfy { ($0.weightKg ?? 0) <= 0 })
                #expect(target.reasons.contains(.repeatWithoutComparableSets))
            }
        }
    }

    @Test func unweightedRepetitionsCanStillProgress() {
        let exercise = Exercise(name: "Pull-up", primaryMuscles: [.back], equipment: .bodyweight,
                                progressionProfile: .bodyweightStrength)
        let history = [StrengthSession(name: "Fixture", startedAt: .distantPast, entries: [
            ExerciseEntry(exerciseID: exercise.id, sets: (0..<3).map { _ in
                WorkoutSet(weightKg: 0, reps: 8, rpe: 8)
            }),
        ])]
        let settings = ProgressionSettings(scheme: .doubleProgression(sets: 3, minReps: 8, maxReps: 12, targetRPE: 8),
                                           incrementKg: 0)
        let target = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: settings,
                                                    context: .init(routine: nil)).target
        #expect(target.sets.map(\.reps) == [9, 9, 9])
        #expect(target.reasons.contains(.addRepsBeforeLoad))
    }

    @Test func repCycleUsesLatestComparableEstimate() {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell,
                                progressionProfile: .primary)
        let prior = session(exercise, reps: 12, ratings: [8, 8, 8], day: 1)
        let latest = session(exercise, reps: 6, ratings: [8, 8, 8], day: 2)
        let settings = ProgressionSettings(scheme: .repCycle(sets: 3, repBlocks: [6, 4], targetRPE: 8),
                                           incrementKg: 2.5)
        let target = RoutineExerciseTargets.resolve(exercise, sessions: [prior, latest], stored: settings,
                                                    context: .init(routine: nil)).target
        #expect((target.sets.first?.weightKg ?? 0) > 100)
        let highReps = session(exercise, reps: 13, ratings: [8, 8, 8], day: 2)
        let held = RoutineExerciseTargets.resolve(exercise, sessions: [prior, highReps], stored: settings,
                                                  context: .init(routine: nil)).target
        #expect(held.sets.allSatisfy { ($0.weightKg ?? 0) <= 100 })
    }

    @Test func weeklyOffsetsCannotOverrideAnUncertainLoadHold() {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell,
                                progressionProfile: .primary)
        let history = [StrengthSession(name: "Fixture", startedAt: .distantPast, entries: [
            ExerciseEntry(exerciseID: exercise.id, sets: [
                WorkoutSet(weightKg: 100, reps: 6, rpe: 8),
                WorkoutSet(weightKg: 100, reps: 6, rpe: 8),
                WorkoutSet(weightKg: 95, reps: 6, rpe: 8),
            ]),
        ])]
        let settings = ProgressionSettings(scheme: .rpeBased(sets: 3, reps: 5, targetRPE: 8), incrementKg: 2.5)
        for offset in [-1.0, 1.0] {
            let dose = RoutineSessionDose.plannedWeek(1, .init(week: 1, rpeOffset: offset))
            let target = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: settings,
                                                        context: .init(routine: nil, dose: dose)).target
            #expect(target.sets.count == 3)
            #expect(target.sets.allSatisfy { ($0.weightKg ?? 0) <= 100 && $0.targetRPE == 8 + offset })
            #expect(target.reasons.contains(.repeatWithoutComparableSets))
            if offset < 0 { #expect((target.sets.first?.weightKg ?? 100) < 100) }
        }
    }

    @Test func weeklyIncreaseCannotRaiseAnEqualEstimateWithoutEffort() {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell,
                                progressionProfile: .primary)
        let history = [session(exercise, reps: 4, ratings: [8, 8, 8, nil], day: 1)]
        let settings = ProgressionSettings(scheme: .rpeBased(sets: 4, reps: 4, targetRPE: 8), incrementKg: 2.5)
        let normal = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: settings,
                                                    context: .init(routine: nil)).target
        #expect(normal.sets.allSatisfy { $0.weightKg == 100 })
        let dose = RoutineSessionDose.plannedWeek(1, .init(week: 1, rpeOffset: 1))
        let adjusted = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: settings,
                                                      context: .init(routine: nil, dose: dose)).target
        #expect(adjusted.sets.allSatisfy { $0.weightKg == 100 && $0.targetRPE == 9 })
        #expect(adjusted.reasons.contains(.repeatWithoutEffort))
        #expect(!adjusted.reasons.contains { $0.claimsProgress })
    }

    @Test func weeklyDosePreservesAssistanceHoldAndEasierAdjustments() {
        let base = ExerciseTarget(sets: [.init(weightKg: 20, reps: 5, targetRPE: 8)],
                                  reasons: [.repeatWithoutEffort])
        for (proposed, expected) in [(15.0, 20.0), (25.0, 25.0)] {
            let adjusted = ExerciseTarget(sets: [.init(weightKg: proposed, reps: 5, targetRPE: 8)],
                                          reasons: base.reasons)
            let held = AutomaticEffortPolicy.preservingHold(adjusted, from: base, assisted: true)
            #expect(held.sets.first?.weightKg == expected)
            #expect(held.reasons == base.reasons)
        }
    }

    @Test func explicitPrescriptionAndStricterRecoveryCeilingCompose() {
        let exercise = Exercise(name: "Bench", primaryMuscles: [.chest], equipment: .barbell,
                                progressionProfile: .primary)
        let scheme = ProgressionScheme.doubleProgression(sets: 3, minReps: 10, maxReps: 12, targetRPE: 8.5)
        let routine = Routine(name: "Push", exerciseIDs: [exercise.id], prescriptions: [
            RoutinePrescription(exerciseID: exercise.id, scheme: scheme),
        ])
        let history = [session(exercise, reps: 12, ratings: [8, 8, 8], day: 1)]
        let normal = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: nil,
                                                    context: .init(routine: routine, focus: .strength))
        let capped = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: nil,
                                                    context: .init(routine: routine, focus: .strength, maximumRPE: 7))
        let maintained = RoutineExerciseTargets.resolve(exercise, sessions: history, stored: nil,
                                                        context: .init(routine: routine, maintenanceSets: 2))
        #expect(normal.settings.scheme == scheme)
        #expect(normal.target.sets.first?.targetRPE == 8.5)
        #expect(capped.target.sets.count == 3)
        #expect(capped.target.sets.allSatisfy { $0.targetRPE <= 7 && ($0.weightKg ?? 0) <= 100 })
        #expect(capped.target.reasons.contains(.rotationEffortCap(maximumRPE: 7)))
        #expect(maintained.target.sets.count == 2)
        #expect(maintained.target.reasons.contains(.strengthMaintenance))
    }
}
