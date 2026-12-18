import Analytics
import Domain
import Foundation
import PresentationKit
import Testing
@testable import TrendsPresentation

struct StrengthProgressTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let calendar = Calendar(identifier: .gregorian)
    private let exercise = Exercise(name: "Lateral raise", primaryMuscles: [.sideDelts], equipment: .dumbbell)

    @Test func strengthSessionSelectionOpensReportWhileRunKeepsItsDetailRoute() {
        let sessionID = UUID()
        let setID = UUID()
        let strength = PerformanceSession.strength(sessionID: sessionID, setID: setID)
        let run = PerformanceSession.run(RunActivity(
            id: UUID().uuidString, source: .garmin, startedAt: now, durationSeconds: 1_800, distanceMeters: 5_000
        ))

        #expect(strength.reportSessionID == sessionID)
        #expect(run.reportSessionID == nil)
    }

    @Test func recordedMetricShowsBothSourcesInChronologicalOrder() throws {
        let imported = workout(.strongImport, daysAgo: 10, loads: [8, 10])
        let local = workout(.app, daysAgo: 3, loads: [10, 12])
        let older = workout(.app, daysAgo: 40, loads: [9])
        let series = try heaviest([local, older, imported])

        let importedSet = try #require(imported.entries.first?.sets.last)
        let localSet = try #require(local.entries.first?.sets.last)
        #expect(series.points.map(\.id) == [
            .strength(sessionID: imported.id, setID: importedSet.id),
            .strength(sessionID: local.id, setID: localSet.id)
        ])
        #expect(series.points.map(\.source) == [.strongImport, .app])
        #expect(series.points.map(\.value) == [10, 12])
        #expect(series.hasMultipleSources)
        #expect(series.best?.source == .app)
        #expect(!series.hasComparableChange)
        #expect(series.comparison == L10n.format("Sessions this period {1} · Previous period {2}", "2", "1"))
    }

    @Test func medianChangeRequiresTheSameSourceAcrossBothPeriods() throws {
        let recent = workout(.app, daysAgo: 3, loads: [12])
        let olderImport = workout(.strongImport, daysAgo: 40, loads: [9])
        let olderLocal = workout(.app, daysAgo: 40, loads: [9])
        let mixed = try heaviest([recent, olderImport])
        let local = try heaviest([recent, olderLocal])
        let counts = L10n.format("Sessions this period {1} · Previous period {2}", "1", "1")

        #expect(!mixed.hasMultipleSources)
        #expect(mixed.comparison == counts)
        #expect(local.comparison == L10n.format("Median change {1} · {2}", "+3 kg", counts))
        #expect(local.hasComparableChange)
    }

    private func heaviest(_ workouts: [StrengthSession]) throws -> PerformanceSeries {
        let window = PerformanceComparison(through: CalendarDay(now, calendar: calendar), days: 30, calendar: calendar)
        let progress = PerformanceProgress(window: window, format: Format(locale: Locale(identifier: "en_US")))
        let sets = StrengthPerformance.recordedSets(in: workouts, through: now)
        let lift = try #require(progress.strengthOptions(
            sets, exercises: [exercise], sessions: workouts, storedSettings: [:], routines: [], now: now
        ).first)
        return try #require(progress.strengthSeries(lift, profile: nil, now: now, calendar: calendar).first)
    }

    @Test func estimatedTrendExplainsCoverageLimitsAndEngineStatus() throws {
        let bench = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bench Press (Barbell)" })
        let workouts = (0..<6).map { offset in
            let session = StrengthSession(
                name: "Strength session",
                startedAt: now.addingTimeInterval(-Double(49 - offset * 7) * 86_400),
                endedAt: now.addingTimeInterval(-Double(49 - offset * 7) * 86_400 + 600),
                entries: [ExerciseEntry(
                    exerciseID: bench.id,
                    sets: [WorkoutSet(weightKg: 100 + Double(offset), reps: 5, rpe: 9)]
                )], source: .app
            )
            return session
        }
        let window = PerformanceComparison(through: CalendarDay(now, calendar: calendar), days: 30, calendar: calendar)
        let progress = PerformanceProgress(window: window, format: Format(locale: Locale(identifier: "en_US")))
        let sets = StrengthPerformance.recordedSets(in: workouts, through: now)
        let lift = try #require(progress.strengthOptions(
            sets, exercises: [bench],
            sessions: workouts, storedSettings: [:], routines: [], now: now
        ).first)
        let estimated = try #require(progress.strengthSeries(lift, profile: nil, now: now, calendar: calendar)
            .first { $0.id == "estimated" })

        let sharedTarget = RoutineExerciseTargets.resolve(
            bench, sessions: workouts, stored: nil, context: .init(routine: nil)
        ).target
        #expect(lift.target == sharedTarget)
        #expect(lift.baselinePrescription(format: estimated.format) != nil)

        #expect(estimated.context?.contains("Estimated 1RM is a heuristic") == true)
        #expect(estimated.trendAccessibilitySummary?.contains("Comparable sessions") == true)
        #expect(estimated.trendAccessibilitySummary?.contains("Trend method: heuristic") == true)
        #expect(estimated.trendAccessibilitySummary?.contains("Progression status:") == true)
    }

    @Test func estimatedTrendOmitsUnfinishedSetsAndChangedEquipment() throws {
        let bench = try #require(ExerciseCatalog.builtIn.first { $0.name == "Bench Press (Barbell)" })
        let work = WorkoutSet(weightKg: 90, reps: 5, rpe: 9)
        let warmup = WorkoutSet(kind: .warmup, weightKg: 100, reps: 5, rpe: 9)
        let drop = WorkoutSet(kind: .dropSet, weightKg: 110, reps: 5, rpe: 9)
        let heavier = WorkoutSet(weightKg: 140, reps: 5, rpe: 9)
        let changedEquipment = RecordedExerciseTarget(sets: [], unavailableSetIndices: [], differentEquipment: true)
        let session = StrengthSession(
            name: "Strength session", startedAt: now.addingTimeInterval(-86_400), endedAt: now,
            entries: [
                ExerciseEntry(exerciseID: bench.id, sets: [work, warmup, drop]),
                ExerciseEntry(exerciseID: bench.id, sets: [heavier], countsForProgression: false),
                ExerciseEntry(exerciseID: bench.id, sets: [heavier], equipmentAdjustedTarget: changedEquipment)
            ], source: .app
        )
        let sets = StrengthPerformance.recordedSets(in: [session], through: now)
        #expect(StrengthPerformance.estimatedOneRepMax(in: sets, exercise: bench).map(\.set.setID) == [work.id])
    }

    @Test func guidanceUsesExistingRepLoadAndDeloadPrescriptions() {
        let format = Format(locale: Locale(identifier: "en_US"))
        func check(weight: Double, reps: Int, reason: ProgressionReason, status: ExerciseStatus) {
            let option = liftOption(weight: weight, reps: reps, reason: reason, status: status)
            let dose = L10n.format("{1} × {2}", format.weight(weight), String(reps))
            let expected = L10n.format("Baseline progression prescription: {1}", dose)
            #expect(option.baselinePrescription(format: format) == expected)
            #expect(option.targetEvidence?.contains(reason.evidence.level.displayName) == true)
            #expect(option.exerciseID == exercise.id)
        }
        check(weight: 100, reps: 6, reason: .addRepsBeforeLoad, status: .progressing)
        check(weight: 102.5, reps: 5, reason: .allRepsCompleted, status: .progressing)
        check(weight: 85, reps: 5, reason: .deloadWeek(sets: 1, loadReduction: 0.15, maximumRPE: 7),
              status: .stalled(suggestions: [.deloadLift(loadReduction: 0.15)]))
        let stalled = liftOption(weight: 85, reps: 5, reason: .resetAfterMisses(consecutiveMisses: 3),
                                 status: .stalled(suggestions: [.deloadLift(loadReduction: 0.15)]))
        #expect(stalled.progressionStatus == L10n.text("Progression status: stall finding"))
    }

    @Test func guidanceSuppressesUnfoundedOrIncompleteTargets() {
        let format = Format(locale: Locale(identifier: "en_US"))
        let cases: [(Double?, ProgressionReason)] = [(nil, .noHistory), (100, .noHistory), (nil, .repeatBaseline)]
        for (load, reason) in cases {
            let option = liftOption(weight: load, reps: 5, reason: reason, status: .notEnoughData)
            #expect(option.baselinePrescription(format: format) == nil)
            #expect(option.progressionStatus == L10n.text("Progression status: insufficient comparable history"))
        }
    }

    private func liftOption(
        weight: Double?, reps: Int, reason: ProgressionReason, status: ExerciseStatus
    ) -> StrengthPerformanceOption {
        StrengthPerformanceOption(
            id: exercise.id.uuidString, title: exercise.name, exercise: exercise,
            sets: [],
            target: ExerciseTarget(sets: [PlannedSet(weightKg: weight, reps: reps, targetRPE: 8)], reasons: [reason]),
            status: status
        )
    }

    private func workout(_ source: DataSourceKind, daysAgo: Int, loads: [Double]) -> StrengthSession {
        let start = now.addingTimeInterval(-Double(daysAgo) * 86_400)
        return StrengthSession(
            name: "Strength session", startedAt: start, endedAt: start.addingTimeInterval(600),
            entries: [ExerciseEntry(exerciseID: exercise.id, sets: loads.map { WorkoutSet(weightKg: $0, reps: 8) })],
            source: source
        )
    }
}
