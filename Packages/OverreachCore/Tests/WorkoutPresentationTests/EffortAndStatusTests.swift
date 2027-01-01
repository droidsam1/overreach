import Analytics
import Domain
import Fixtures
import Foundation
import PresentationKit
import Testing
@testable import WorkoutPresentation

@MainActor
@Suite("Effort scale, status explanations and unfinished exercises")
struct EffortAndStatusTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private let bench = Exercise(name: "Bench Press", primaryMuscles: [.chest], equipment: .barbell)
    private let row = Exercise(name: "Row", primaryMuscles: [.back], equipment: .barbell)
    private let format = Format(locale: Locale(identifier: "en_US"))

    @Test func comparableSetsHoldExplainsTheLoadRatherThanRequestingEffort() {
        let target = ExerciseTarget(sets: [.init(weightKg: 100, reps: 4, targetRPE: 8)],
                                    reasons: [.repeatWithoutComparableSets])
        let context = ReasonContext(exercise: bench, target: target,
                                    scheme: .rpeBased(sets: 1, reps: 4, targetRPE: 8), format: format)
        #expect(ProgressionReason.repeatWithoutComparableSets.instruction(context)
            == "Load increase withheld. Comparable working sets at the same weight are needed.")
    }

    @Test func missingEstimateExplainsTheRepLimit() {
        let target = ExerciseTarget(sets: [.init(weightKg: 100, reps: 4, targetRPE: 8)],
                                    reasons: [.repeatWithoutUsableEstimate])
        let context = ReasonContext(exercise: bench, target: target,
                                    scheme: .rpeBased(sets: 1, reps: 4, targetRPE: 8), format: format)
        #expect(ProgressionReason.repeatWithoutUsableEstimate.instruction(context)
            == "Load increase withheld. An estimate needs a loaded set of 12 reps or fewer.")
    }

    @Test func completedReportSharesBothHoldExplanations() {
        let settings = ProgressionSettings(scheme: .rpeBased(sets: 3, reps: 5, targetRPE: 8), incrementKg: 2.5)
        for mixed in [true, false] {
            let sets = mixed
                ? [WorkoutSet(weightKg: 100, reps: 6, rpe: 8), WorkoutSet(weightKg: 100, reps: 6, rpe: 8),
                   WorkoutSet(weightKg: 95, reps: 6, rpe: 8)]
                : (0..<3).map { _ in WorkoutSet(weightKg: 100, reps: 13, rpe: 8) }
            let history = StrengthSession(name: "Push", startedAt: now.addingTimeInterval(-86_400), entries: [
                ExerciseEntry(exerciseID: bench.id, sets: sets),
            ])
            let completed = StrengthSession(name: "Push", startedAt: now, entries: [
                ExerciseEntry(exerciseID: bench.id, sets: sets),
            ])
            let review = SessionReviewer.review(completed, history: [history], exercises: [bench],
                                                settings: [bench.id: settings])
            let report = SessionReport(review: review, effortScale: .rpe, format: format)
            let expected = mixed
                ? "Load increase withheld. Comparable working sets at the same weight are needed."
                : "Load increase withheld. An estimate needs a loaded set of 12 reps or fewer."
            #expect(report.rows.first?.details.contains(expected) == true)
            #expect(report.shareText.contains(expected))
        }
    }

    @Test func lowEffortRatingHasItsOwnExplanation() {
        let target = ExerciseTarget(sets: [.init(weightKg: 100, reps: 4, targetRPE: 8)], reasons: [.repeatWithLowRPE])
        let context = ReasonContext(exercise: bench, target: target,
                                    scheme: .rpeBased(sets: 1, reps: 4, targetRPE: 8), format: format)
        #expect(ProgressionReason.repeatWithLowRPE.instruction(context)
            == "Load increase withheld. The logged effort was below the range used for estimates.")
    }

    private func session(daysAgo: Double, weight: Double, reps: [Int]) -> StrengthSession {
        StrengthSession(
            name: "Push",
            startedAt: now.addingTimeInterval(-daysAgo * 86_400),
            entries: [ExerciseEntry(exerciseID: bench.id, sets: reps.map { WorkoutSet(weightKg: weight, reps: $0, rpe: 8) })]
        )
    }

    private func makeModel(history: [StrengthSession] = []) async -> (WorkoutModel, TestStore) {
        let store = TestStore(exercises: [bench, row], sessions: history)
        let fixedNow = now
        let model = WorkoutModel(
            workouts: store, exercises: store, progression: store, profiles: store, clock: { fixedNow }
        )
        await model.load()
        model.start()
        return (model, store)
    }

    // MARK: Effort scale

    @Test func repsInReserveChangesHowTargetsReadAndIsRemembered() async throws {
        let (model, store) = await makeModel(history: [session(daysAgo: 3, weight: 60, reps: [9, 9, 9])])
        // Stored settings: the engine progresses instead of offering a first progression.
        try await store.save(ProgressionSettings(for: bench), for: bench.id)
        await model.add(exerciseID: bench.id)
        #expect(try #require(model.exercises.first).summary(format: format).targetLine.hasSuffix("@ RPE 8"))
        // Adding reps before load: a reading on load vs rep progression.
        #expect(try #require(model.exercises.first).summary(format: format).readings.contains {
            $0.url.absoluteString.contains("peerj.com/articles/14142")
        })

        await model.setEffortScale(.repsInReserve)

        #expect(model.showsRepsInReserve)
        #expect(try #require(model.exercises.first).summary(format: format).targetLine.hasSuffix("@ RIR 2"))
        #expect(try await store.profile().effortScale == .repsInReserve)

        let fresh = WorkoutModel(workouts: store, exercises: store, progression: store, profiles: store)
        await fresh.load()
        #expect(fresh.effortScale == .repsInReserve)
    }

    @Test func failedEffortChoiceKeepsTheOldScaleUntilRetry() async throws {
        let (model, store) = await makeModel()
        await store.setFailing(true)
        await model.setEffortScale(.repsInReserve)
        #expect(model.effortSaveError != nil)
        #expect(model.effortScale == .rpe)
        #expect(await store.profile().effortScale == .rpe)
        await store.setFailing(false)
        await model.retryEffortSave()
        #expect(model.effortSaveError == nil)
        #expect(model.effortScale == .repsInReserve)
        #expect(await store.profile().effortScale == .repsInReserve)
    }

    @Test func effortTextConvertsRPEToRepsInReserve() {
        #expect(EffortScale.rpe.text(rpe: 8.5, format: format) == "RPE 8.5")
        #expect(EffortScale.repsInReserve.text(rpe: 8.5, format: format) == "RIR 1.5")
        #expect(EffortScale.repsInReserve.text(rpe: 10, format: format) == "RIR 0")
    }

    @Test func profilesWithoutAScaleLogRPE() throws {
        let old = Data(#"{"cycleTracking":"off","declaredBlocks":[]}"#.utf8)
        #expect(try JSONDecoder().decode(AthleteProfile.self, from: old).effortScale == .rpe)
    }

    // MARK: Status explanations

    @Test func aStallExplainsItsNumbersAndEvidence() async throws {
        // Six sessions at 60 × 10, then three where the target (more reps) was missed.
        let history = (0..<6).map { session(daysAgo: Double(30 - $0 * 3), weight: 60, reps: [10, 10, 10]) }
            + (0..<3).map { session(daysAgo: Double(9 - $0 * 3), weight: 60, reps: [10, 10, 9]) }
        let (model, _) = await makeModel(history: history)
        await model.add(exerciseID: bench.id)

        let summary = try #require(model.exercises.first).summary(format: format)
        #expect(summary.isStalled)
        let explanation = try #require(summary.statusExplanation)
        #expect(explanation.hasPrefix("Stalled: your best estimated 1RM in the last 3 sessions ("))
        #expect(explanation.contains("does not beat the 6 before ("))
        #expect(explanation.contains("you missed the target in 3 of them."))
        #expect(explanation.contains("Last time you were 1 rep short."))
        #expect(explanation.hasSuffix("(coaching heuristic)"))
        #expect(summary.stallSuggestions.first?.contains("Change the rep range") == true)
        #expect(summary.stallSuggestions.contains { $0.contains("Are smaller load increments available?") })
        #expect(summary.stallSuggestions.first?.hasSuffix("(coaching heuristic)") == true)
    }

    @Test func workoutShowsLoggedVolumeBesideTheOptionalSet() async throws {
        let calendar = Calendar.current
        let week = try #require(calendar.dateInterval(of: .weekOfYear, for: now))
        let prior = try #require(calendar.dateInterval(of: .weekOfYear, for: week.start.addingTimeInterval(-1)))
        let accessory = Exercise(name: "Fly", primaryMuscles: [.chest])
        let volume = StrengthSession(
            name: "Volume", startedAt: prior.start.addingTimeInterval(60),
            endedAt: prior.start.addingTimeInterval(3600),
            entries: [ExerciseEntry(exerciseID: accessory.id,
                                    sets: Array(repeating: WorkoutSet(weightKg: 20, reps: 8), count: 21))]
        )
        let history = (0..<6).map { session(daysAgo: Double(35 - $0 * 3), weight: 60, reps: [10, 10, 10]) }
            + (0..<3).map { session(daysAgo: Double(9 - $0 * 3), weight: 60, reps: [10, 10, 9]) }
        let completed = history.map { session in
            var completed = session
            completed.endedAt = session.startedAt.addingTimeInterval(60)
            return completed
        } + [volume]
        let store = TestStore(exercises: [bench, accessory], sessions: completed)
        let fixedNow = now
        let model = WorkoutModel(workouts: store, exercises: store, progression: store, profiles: store,
                                 clock: { fixedNow })
        await model.load()
        model.start()
        await model.add(exerciseID: bench.id)
        let summary = try #require(model.exercises.first).summary(format: format)
        #expect(summary.stallSuggestions.contains { $0.contains("fractional sets") && $0.contains("coaching range") })
    }

    @Test func progressIsExplainedToo() async throws {
        let history = (0..<6).map { session(daysAgo: Double(30 - $0 * 3), weight: 60, reps: [10, 10, 10]) }
            + (0..<3).map { session(daysAgo: Double(9 - $0 * 3), weight: 65, reps: [10, 10, 10]) }
        let (model, _) = await makeModel(history: history)
        await model.add(exerciseID: bench.id)
        let exercise = try #require(model.exercises.first)
        let explanation = try #require(exercise.summary(format: format).statusExplanation)
        #expect(explanation.hasPrefix("Progressing: your best estimated 1RM in the last 3 sessions"))
    }

    @Test func withoutEnoughHistoryThereIsNoExplanation() async throws {
        let (model, _) = await makeModel(history: [session(daysAgo: 3, weight: 60, reps: [10, 10, 10])])
        await model.add(exerciseID: bench.id)
        #expect(try #require(model.exercises.first).summary(format: format).statusExplanation == nil)
    }

    // MARK: Unfinished exercises

    @Test func finishingWithUnfinishedExercisesAsksFirst() async throws {
        let (model, store) = await makeModel()
        await model.add(exerciseID: bench.id)
        await model.add(exerciseID: row.id)
        let bench = model.exercises[0]
        model.setDone(true, set: bench.workingSets[0].id, in: bench.id)
        for set in model.exercises[1].workingSets {
            model.setDone(true, set: set.id, in: model.exercises[1].id)
        }

        #expect(model.unfinishedExerciseNames == ["Bench Press"])
        await model.requestFinish()
        #expect(model.isConfirmingUnfinished)
        #expect(model.isSessionActive)
        #expect(model.unfinishedExplanation.hasPrefix("Unfinished: Bench Press."))

        #expect(await model.finish(countingUnfinished: false))
        let saved = try #require(try await store.sessions(from: .distantPast, to: .distantFuture).first)
        #expect(saved.entries.map(\.countsForProgression) == [false, true])
        #expect(saved.entries.first?.sets.count == 1)
    }

    @Test func aCompleteSessionFinishesWithoutAsking() async {
        let (model, _) = await makeModel()
        await model.add(exerciseID: row.id)
        for set in model.exercises[0].workingSets {
            model.setDone(true, set: set.id, in: model.exercises[0].id)
        }
        await model.requestFinish()
        #expect(!model.isConfirmingUnfinished)
        #expect(!model.isSessionActive)
    }

    @Test func unfinishedEntriesDoNotMoveTheTargets() {
        let full = session(daysAgo: 6, weight: 60, reps: [10, 10, 10])
        var partial = session(daysAgo: 3, weight: 60, reps: [11])
        partial.entries[0].countsForProgression = false
        let exposures = ExerciseExposure.history(of: bench.id, in: [full, partial])
        #expect(exposures.count == 1)
        let target = ProgressionTargets.next(history: exposures, settings: ProgressionSettings(for: bench))
        #expect(target.sets.map(\.reps) == [11, 11, 11])
    }

    @Test func oldEntriesCount() throws {
        let json = #"{"id":"\#(UUID().uuidString)","exerciseID":"\#(UUID().uuidString)","sets":[]}"#
        #expect(try JSONDecoder().decode(ExerciseEntry.self, from: Data(json.utf8)).countsForProgression)
    }

    // MARK: Deload week (ADR-0027)

    @Test func duringADeloadWeekTargetsAreReduced() async throws {
        let history = [session(daysAgo: 3, weight: 60, reps: [12, 12, 12])]
        let (normal, store) = await makeModel(history: history)
        await normal.add(exerciseID: bench.id)
        let usual = try #require(normal.exercises.first).target
        #expect(normal.deloadNotice == nil)

        var profile = try await store.profile()
        profile.deloads = [DeloadRecord(start: CalendarDay(now.addingTimeInterval(-86_400)), days: 7)]
        try await store.save(profile)
        let fixedNow = now
        let deloading = WorkoutModel(
            workouts: store, exercises: store, progression: store, profiles: store, clock: { fixedNow }
        )
        await deloading.load()
        deloading.start()
        await deloading.add(exerciseID: bench.id)

        let reduced = try #require(deloading.exercises.first).target
        #expect(deloading.deloadNotice != nil)
        #expect(reduced.sets.count == max(1, Int((Double(usual.sets.count) * 0.5).rounded())))
        #expect((reduced.sets.first?.weightKg ?? 0) < (usual.sets.first?.weightKg ?? 0))
        #expect(reduced.sets.allSatisfy { $0.targetRPE <= 7 })
        let line = try #require(deloading.exercises.first).summary(format: format)
        #expect(line.reasons.first?.contains("Deload week") == true)
    }

    @Test func aDeloadWeekKeepsTheAssistanceOfAnAssistedExercise() async throws {
        let pullUp = Exercise(name: "Assisted Pull Up", primaryMuscles: [.lats], equipment: .machine,
                              progressionProfile: .assistedBodyweight)
        let past = StrengthSession(
            name: "Pull", startedAt: now.addingTimeInterval(-3 * 86_400),
            entries: [ExerciseEntry(exerciseID: pullUp.id, sets: Array(
                repeating: WorkoutSet(weightKg: 30, reps: 8, rpe: 8), count: 3))]
        )
        let store = TestStore(exercises: [pullUp], sessions: [past])
        var profile = AthleteProfile()
        profile.deloads = [DeloadRecord(start: CalendarDay(now.addingTimeInterval(-86_400)), days: 7)]
        try await store.save(profile)
        let fixedNow = now
        let model = WorkoutModel(
            workouts: store, exercises: store, progression: store, profiles: store, clock: { fixedNow }
        )
        await model.load()
        model.start()
        await model.add(exerciseID: pullUp.id)

        let entry = try #require(model.exercises.first)
        #expect(!entry.target.sets.isEmpty)
        #expect(entry.target.sets.allSatisfy { $0.weightKg == 30 })
        #expect(entry.summary(format: format).reasons.first?.contains("same assistance") == true)
    }

    @Test func aDeloadThatEndedNoLongerReducesTargets() async throws {
        let store = TestStore(exercises: [bench, row], sessions: [session(daysAgo: 3, weight: 60, reps: [12, 12, 12])])
        var profile = AthleteProfile()
        profile.deloads = [DeloadRecord(start: CalendarDay(now.addingTimeInterval(-10 * 86_400)), days: 7)]
        try await store.save(profile)
        let fixedNow = now
        let model = WorkoutModel(workouts: store, exercises: store, progression: store, profiles: store, clock: { fixedNow })
        await model.load()

        #expect(model.deloadPlan == nil)
    }
}

