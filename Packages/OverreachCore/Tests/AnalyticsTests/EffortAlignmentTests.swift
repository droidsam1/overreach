import Analytics
import Domain
import Foundation
import Testing

struct EffortAlignmentTests {
    private let exerciseID = UUID()
    private let routineID = UUID()
    private let today = Date(timeIntervalSince1970: 1_800_000_000)
    private var calendar: Calendar {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return value
    }

    private func entry(
        _ ratings: [Double?], exercise: UUID? = nil, load: Double = 100,
        reps: Int = 8, effort: Double = 8, reducedAfterFirst: Bool = false
    ) -> ExerciseEntry {
        let starting = RecordedExerciseTarget.Set(weightKg: load, reps: reps, targetRPE: effort)
        var effective = Array(repeating: starting, count: ratings.count)
        if reducedAfterFirst {
            for index in effective.indices.dropFirst() { effective[index].weightKg = load * 0.9 }
        }
        let sets = ratings.enumerated().map { index, rating in
            WorkoutSet(weightKg: effective[index].weightKg, reps: reps, rpe: rating)
        }
        var target = RecordedExerciseTarget(sets: effective, unavailableSetIndices: [])
        target.performedSetIDs = Dictionary(uniqueKeysWithValues: sets.enumerated().map { ($0.offset, $0.element.id) })
        target.isReducedDay = false
        if reducedAfterFirst { target.startingSets = Array(repeating: starting, count: ratings.count) }
        return ExerciseEntry(exerciseID: exercise ?? exerciseID, sets: sets, recordedStrengthTarget: target)
    }

    private func session(_ entries: [ExerciseEntry], daysAgo: Int = 0) -> StrengthSession {
        StrengthSession(
            name: "Upper", startedAt: calendar.date(byAdding: .day, value: -daysAgo, to: today) ?? today,
            entries: entries, routineID: routineID
        )
    }

    private func findings(_ current: ExerciseEntry, _ earlier: ExerciseEntry) -> [EffortAlignment.Finding] {
        EffortAlignment.findings(
            for: session([current]), history: [session([earlier], daysAgo: 7)], calendar: calendar
        )
    }

    @Test func reducedDaysCanReportHarderButNeverEasier() {
        func reducedDay(_ ratings: [Double?]) -> ExerciseEntry {
            var value = entry(ratings)
            value.countsForProgression = false
            value.recordedStrengthTarget?.isReducedDay = true
            return value
        }
        #expect(findings(reducedDay([10, 10, 10]), entry([10, 10, 10])).map(\.direction) == [.harder])
        #expect(findings(entry([10, 10, 10]), reducedDay([10, 10])).map(\.direction) == [.harder])
        #expect(findings(reducedDay([6, 6, 6]), entry([6, 6, 6])).isEmpty)
    }

    @Test func unloadedWorkIsComparedToo() {
        let result = findings(entry([10, 10, 10], load: 0), entry([10, 10, 10], load: 0))
        #expect(result.map(\.direction) == [.harder])
    }

    @Test func repeatedEasyWorkReportsObservedPrescriptionAndPreviousExposure() throws {
        let previous = session([entry([7, 6.5, 8])], daysAgo: 7)
        let current = session([entry([7, 7, 8])])
        let result = try #require(EffortAlignment.findings(
            for: current, history: [previous], calendar: calendar
        ).first)
        #expect(result.exerciseID == exerciseID)
        #expect(result.previousSessionID == previous.id)
        #expect(result.previousDate == previous.startedAt)
        #expect(result.direction == .easier)
        #expect(result.currentSets.planned == 3)
        #expect(result.currentSets.completed == 3)
        #expect(result.previousSets.comparable == 3)
        #expect(result.matchedSets == 6)
        #expect(result.offTargetSets == 4)
        #expect(result.typicalRPE == 7)
        #expect(result.targetRPE == 8)
        #expect(result.evidence.contains(EvidenceReference(key: "repeated-effort-mismatch", level: .heuristic)))
    }

    @Test func repeatedHardWorkRequiresSameDirectionAcrossBothExposures() {
        #expect(findings(entry([9.5, 9.5, 8]), entry([10, 9.5, 8])).first?.direction == .harder)
        #expect(findings(entry([9.5, 9.5, 8]), entry([7, 7, 8])).isEmpty)
        #expect(findings(entry([9, 9, 9]), entry([9, 9, 9])).isEmpty)
        #expect(findings(entry([7.5, 7.5, 8]), entry([7.5, 7.5, 8])).isEmpty)
    }

    @Test func bothExposuresNeedTwoRatingsAndMajorityCoverage() {
        let complete = entry([7, 7, 7])
        for incomplete in [entry([7, nil, nil]), entry([7, 7, nil, nil]), entry([7, 8, 8])] {
            #expect(findings(complete, incomplete).isEmpty)
            #expect(findings(incomplete, complete).isEmpty)
        }
        #expect(findings(entry([7, 7, nil]), complete).count == 1)
    }

    @Test func conflictingRatingsSuppressFinding() {
        #expect(findings(entry([7, 7, 10]), entry([7, 7, 7])).isEmpty)
        #expect(findings(entry([9.5, 9.5, 7]), entry([9.5, 9.5, 9.5])).isEmpty)
    }

    @Test func acceptedReductionRetainsImmediateHardObservation() {
        let adjusted = entry([10, 8, 8], reducedAfterFirst: true)
        let result = findings(adjusted, adjusted)
        #expect(result.first?.direction == .harder)
        #expect(result.first?.matchedSets == 2)
        #expect(result.first?.offTargetSets == 2)
        #expect(findings(entry([10, nil, nil]), adjusted).isEmpty)
        #expect(findings(entry([9.5, 8, 8], reducedAfterFirst: true), adjusted).isEmpty)
    }

    @Test func lastExposureBlocksSearchingPastMissingOrChangedPrescription() {
        let old = session([entry([7, 7, 7])], daysAgo: 14)
        var missing = entry([7, 7, 7])
        missing.recordedStrengthTarget = nil
        for latest in [
            missing, entry([7, 7, 7], load: 102.5), entry([7, 7, 7], reps: 9), entry([7, 7, 7], effort: 9)
        ] {
            #expect(EffortAlignment.findings(
                for: session([entry([7, 7, 7])]),
                history: [old, session([latest], daysAgo: 7)], calendar: calendar
            ).isEmpty)
        }
    }

    @Test func differentRoutineExerciseAndOldHistoryDoNotQualify() {
        let current = session([entry([7, 7, 7])])
        var otherRoutine = session([entry([7, 7, 7])], daysAgo: 7)
        otherRoutine.routineID = UUID()
        for previous in [
            otherRoutine, session([entry([7, 7, 7], exercise: UUID())], daysAgo: 7),
            session([entry([7, 7, 7])], daysAgo: 43)
        ] {
            #expect(EffortAlignment.findings(for: current, history: [previous], calendar: calendar).isEmpty)
        }
    }

    @Test func sameDayExposureBlocksAnOlderMatch() {
        var sameDay = session([entry([7, 7, 7])])
        sameDay.startedAt = today.addingTimeInterval(-60)
        #expect(EffortAlignment.findings(
            for: session([entry([7, 7, 7])]),
            history: [session([entry([7, 7, 7])], daysAgo: 7), sameDay], calendar: calendar
        ).isEmpty)
    }

    @Test func reducedCappedAndUnlinkedWorkDoesNotQualify() {
        let normal = entry([7, 7, 7])
        var reduced = normal
        reduced.recordedStrengthTarget?.isReducedDay = true
        var legacy = normal
        legacy.recordedStrengthTarget?.isReducedDay = nil
        var unlinked = normal
        unlinked.recordedStrengthTarget?.performedSetIDs = nil
        var equipment = normal
        equipment.recordedStrengthTarget?.differentEquipment = true
        var unavailable = normal
        unavailable.recordedStrengthTarget?.unavailableSetIndices = [1]
        var unfinished = normal
        unfinished.countsForProgression = false
        for excluded in [reduced, legacy, unlinked, equipment, unavailable, unfinished] {
            #expect(findings(normal, excluded).isEmpty)
            #expect(findings(excluded, normal).isEmpty)
        }
        var capped = session([normal])
        capped.rotationCap = .init(action: .capped, maximumRPE: 8)
        #expect(EffortAlignment.findings(
            for: capped, history: [session([normal], daysAgo: 7)], calendar: calendar
        ).isEmpty)
        var cappedBefore = session([normal], daysAgo: 7)
        cappedBefore.rotationCap = .init(action: .capped, maximumRPE: 8)
        #expect(EffortAlignment.findings(
            for: session([normal]), history: [cappedBefore], calendar: calendar
        ).isEmpty)
    }

    @Test func importedWorkDoesNotEstablishComparableEffort() {
        let normal = entry([7, 7, 7])
        var imported = session([normal], daysAgo: 7)
        imported.source = .strongImport
        #expect(EffortAlignment.findings(
            for: session([normal]), history: [imported], calendar: calendar
        ).isEmpty)
        imported.startedAt = today
        #expect(EffortAlignment.findings(
            for: imported, history: [session([normal], daysAgo: 7)], calendar: calendar
        ).isEmpty)
    }

    @Test func mismatchedActualWorkAndDuplicateExercisesDoNotQualify() {
        let normal = entry([7, 7, 7])
        var mismatched = normal
        mismatched.sets[0].weightKg = 90
        mismatched.sets[1].reps = 7
        #expect(findings(mismatched, normal).isEmpty)
        #expect(EffortAlignment.findings(
            for: session([normal, normal]), history: [session([normal], daysAgo: 7)], calendar: calendar
        ).isEmpty)
    }

    @Test func cooccurrenceUsesPreviousSessionIdentity() {
        let secondExercise = UUID()
        let first = entry([7, 7, 7])
        let second = entry([7, 7, 7], exercise: secondExercise)
        let current = session([first, second])
        let together = session([first, second], daysAgo: 7)
        let paired = EffortAlignment.findings(for: current, history: [together], calendar: calendar)
        #expect(paired.count == 2)
        #expect(Set(paired.map(\.previousSessionID)) == [together.id])
        #expect(EffortAlignment.routinePatterns(in: paired).first?.findings.count == 2)
        #expect(EffortAlignment.routinePatterns(in: Array(paired.prefix(1))).isEmpty)
        let separate = EffortAlignment.findings(
            for: current, history: [session([first], daysAgo: 7), session([second], daysAgo: 6)],
            calendar: calendar
        )
        #expect(separate.count == 2)
        #expect(Set(separate.map(\.previousSessionID)).count == 2)
        #expect(EffortAlignment.routinePatterns(in: separate).isEmpty)
    }
    @Test func routineReviewSeparatesDirectionsAndProtectsPriorityLifts() throws {
        let otherHard = UUID()
        let easyIDs = [UUID(), UUID()]
        let entries = [entry([10, 10, 8]), entry([10, 10, 8], exercise: otherHard)]
            + easyIDs.map { entry([7, 7, 8], exercise: $0) }
        let current = session(entries)
        let history = [session(entries, daysAgo: 7)]
        let routine = Routine(id: routineID, name: "Upper", exerciseIDs: entries.map(\.exerciseID))
        let exercises = [
            Exercise(id: exerciseID, name: "Bench press", primaryMuscles: [.chest], secondaryMuscles: [.triceps]),
            Exercise(id: otherHard, name: "Triceps extension", primaryMuscles: [.triceps])
        ]
        let review = SessionReviewer.review(
            current, targets: [:], history: history, exercises: exercises, settings: [:], routine: routine
        )
        #expect(review.routineEffort.first?.effectiveSets == [.chest: 3, .triceps: 4.5])
        #expect(review.routineEffort.map(\.pattern.direction) == [.harder, .easier])
        let preview = try #require(review.routineEffort.first?.volumePreview)
        #expect(preview.exerciseID == otherHard)
        #expect(preview.exerciseSets == 3)
        #expect(preview.combinedSets == 6)
        #expect(review.routineEffort.last?.volumePreview == nil)

        let goal = TrainingGoal(kind: .strength, priorityLifts: [otherHard])
        let protected = SessionReviewer.review(
            current, targets: [:], history: history, exercises: [], settings: [:], routine: routine, goal: goal
        )
        #expect(protected.routineEffort.first?.protectedExerciseIDs == [exerciseID, otherHard])
        #expect(protected.routineEffort.first?.volumePreview == nil)

        let partial = session([entries[0], entry([10, 10, nil], exercise: otherHard)])
        let incomplete = SessionReviewer.review(
            partial, targets: [:], history: history, exercises: exercises, settings: [:], routine: routine
        )
        #expect(incomplete.routineEffort.first?.pattern.findings.count == 2)
        #expect(incomplete.routineEffort.first?.volumePreview == nil)
    }
}
