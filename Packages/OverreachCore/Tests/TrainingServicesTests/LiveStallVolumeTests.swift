import Analytics
import Domain
import Foundation
import PresentationKit
import Testing

@Suite("Live stall advice volume")
struct LiveStallVolumeTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .gmt
        return calendar
    }()
    private let lift = Exercise(name: "Press", primaryMuscles: [.chest])
    private let accessory = Exercise(name: "Fly", primaryMuscles: [.chest])
    private let settings = ProgressionSettings(scheme: .linearLoad(sets: 3, reps: 5, targetRPE: 8), incrementKg: 2.5)

    private func date(_ day: Int) -> Date {
        guard let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: 12)) else {
            preconditionFailure("Invalid fixture date")
        }
        return date
    }

    private func session(_ day: Int, exercise: Exercise, weight: Double, reps: [Int]) -> StrengthSession {
        StrengthSession(name: "Fixture", startedAt: date(day), endedAt: date(day).addingTimeInterval(60),
                        entries: [ExerciseEntry(exerciseID: exercise.id,
                                                sets: reps.map { WorkoutSet(weightKg: weight, reps: $0) })])
    }

    private func history(volume: Int) -> [StrengthSession] {
        let baseline = [1, 4, 7].enumerated().map { index, day in
            session(day, exercise: lift, weight: 95 + Double(index) * 2.5, reps: [5, 5, 5])
        }
        let volumeSession = session(22, exercise: accessory, weight: 20, reps: Array(repeating: 8, count: volume))
        let misses = [[4, 4, 4], [4, 4, 3], [4, 3, 3]].enumerated().map { index, reps in
            session(28 + index, exercise: lift, weight: 102.5, reps: reps)
        }
        return baseline + [volumeSession] + misses
    }

    @Test(arguments: [8, 10, 20, 21])
    func productionAssessmentUsesCompleteWeek(volume: Int) throws {
        let sessions = history(volume: volume)
        let catalog = [lift.id: lift, accessory.id: accessory]
        let status = try #require(LiftStatus.assessAll(
            index: ExposureIndex(sessions: sessions), exercises: catalog, stored: [lift.id: settings],
            routines: [], now: date(31), calendar: calendar
        ).first { $0.exerciseID == lift.id })
        guard case let .stalled(suggestions) = status.status else {
            Issue.record("Expected stall")
            return
        }
        #expect(suggestions.contains(.addSet(weeklySets: Double(volume))) == (volume < 10))
        #expect(suggestions.contains(.removeSet(weeklySets: Double(volume))) == (volume > 20))
        let review = SessionReviewer.review(
            try #require(sessions.last), history: sessions, exercises: [lift, accessory], settings: [lift.id: settings]
        )
        #expect(review.exercises.first?.statusAfter == status.status)
        let later = session(31, exercise: accessory, weight: 20, reps: Array(repeating: 8, count: 30))
        let laterReview = SessionReviewer.review(
            try #require(sessions.last), history: sessions + [later], exercises: [lift, accessory],
            settings: [lift.id: settings]
        )
        #expect(laterReview == review)
    }

    @Test func unknownCoverageDoesNotSuggestVolumeChanges() throws {
        let baseline = [23, 24, 25].enumerated().map { index, day in
            session(day, exercise: lift, weight: 95 + Double(index) * 2.5, reps: [5, 5, 5])
        }
        let sessions = baseline + history(volume: 8).filter { $0.startedAt >= date(28) }
        let status = try #require(LiftStatus.assessAll(
            index: ExposureIndex(sessions: sessions), exercises: [lift.id: lift, accessory.id: accessory],
            stored: [lift.id: settings], routines: [], now: date(31), calendar: calendar
        ).first { $0.exerciseID == lift.id })
        #expect(MuscleBalance.WeeklyMuscleVolume.forLift(
            lift.id, sessions: sessions, exercises: [lift.id: lift, accessory.id: accessory], now: date(31),
            calendar: calendar
        ) == nil)
        guard case let .stalled(unknownSuggestions) = status.status else {
            Issue.record("Expected stall without known volume")
            return
        }
        #expect(!unknownSuggestions.contains(where: isVolumeChange))
        let fallback = LiftStatus.assess(
            exerciseID: lift.id, history: ExerciseExposure.history(of: lift.id, in: history(volume: 8)),
            settings: settings, now: date(31)
        )
        guard case let .stalled(suggestions) = fallback.status else {
            Issue.record("Expected stall")
            return
        }
        #expect(!suggestions.contains(where: isVolumeChange))
    }

    @Test func reducedWeekAndActiveRecoveryKeepOtherOptions() throws {
        let sessions = history(volume: 8)
        let catalog = [lift.id: lift, accessory.id: accessory]
        var reduced = sessions
        let index = try #require(reduced.firstIndex { $0.startedAt == date(22) })
        var target = RecordedExerciseTarget(sets: [], unavailableSetIndices: [])
        target.isReducedDay = true
        reduced[index].entries[0].recordedStrengthTarget = target
        let volume = try #require(MuscleBalance.WeeklyMuscleVolume.forLift(
            lift.id, sessions: reduced, exercises: catalog, now: date(31), calendar: calendar
        ))
        #expect(volume.sets == 8)
        #expect(volume.includesReducedWork)
        let history = ExerciseExposure.history(of: lift.id, in: reduced)
        let status = LiftStatus.assess(
            exerciseID: lift.id, history: history, settings: settings, now: date(31),
            weeklyFractionalSets: volume.sets, allowsSetIncrease: !volume.includesReducedWork
        )
        guard case let .stalled(options) = status.status else {
            Issue.record("Expected stall")
            return
        }
        #expect(!options.contains(where: isVolumeChange))
        #expect(options.contains(.swapVariation(weeks: 3...4)))
        #expect(options.contains(.deloadLift(loadReduction: 0.1)))

        var profile = AthleteProfile()
        profile.deloads = [DeloadRecord(start: CalendarDay(date(30), calendar: calendar), days: 3)]
        #expect(!LiftStatus.allowsSetIncrease(profile: profile, now: date(31), calendar: calendar))
        #expect(LiftStatus.allowsSetIncrease(profile: profile, now: date(28), calendar: calendar))
        let plan = PlanAnalysis.run(
            profile: profile, sessions: sessions, exercises: catalog, settings: [lift.id: settings],
            now: date(31), calendar: calendar
        )
        let row = try #require(plan.liftsToUnblock.first { $0.exerciseID == lift.id })
        #expect(!row.explanation.suggestions.contains(where: isVolumeChange))
    }

    @Test func knownVolumeExplainsItsBasis() throws {
        let status = try #require(LiftStatus.assessAll(
            index: ExposureIndex(sessions: history(volume: 8)),
            exercises: [lift.id: lift, accessory.id: accessory], stored: [lift.id: settings],
            routines: [], now: date(31), calendar: calendar
        ).first { $0.exerciseID == lift.id })
        let suggestion = try #require(status.stallExplanation?.suggestions.first {
            if case .addSet = $0 { return true }
            return false
        })
        let text = suggestion.text(format: Format(locale: Locale(identifier: "en_US")))
        #expect(text.contains("8 fractional sets"))
        #expect(text.contains("last complete week"))
        #expect(text.contains("coaching range of 10–20"))
    }

    private func isVolumeChange(_ suggestion: StallSuggestion) -> Bool {
        switch suggestion {
        case .addSet, .removeSet: true
        default: false
        }
    }
}
