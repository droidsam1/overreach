import Domain
import Foundation
import Testing
import TrainingServices

@Suite("Deload return detail")
struct DeloadReturnSummaryTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let start = CalendarDay(year: 2026, month: 10, day: 1)
    private let exercise = Exercise(name: "Squat", primaryMuscles: [.quadriceps], equipment: .barbell)

    private func day(_ offset: Int) -> CalendarDay { start.adding(days: offset, calendar: calendar) }

    private func session(_ offset: Int, reps: Int, reduced: Bool, sets: Int = 1) -> StrengthSession {
        let date = day(offset).startDate(in: calendar)
        var target = RecordedExerciseTarget(
            sets: [.init(weightKg: 60, reps: 8, targetRPE: 7)], unavailableSetIndices: []
        )
        target.isReducedDay = reduced
        return StrengthSession(
            name: "Legs", startedAt: date, endedAt: date.addingTimeInterval(3600),
            entries: [.init(exerciseID: exercise.id, sets: (0..<sets).map { _ in WorkoutSet(weightKg: 60, reps: reps) },
                            recordedStrengthTarget: target)]
        )
    }

    @Test func onlyRepeatedMatchedLiftsAppearWithDoseAndOptionalFeedback() throws {
        var first = DeloadFollowUp(acceptedOn: day(15))
        first.record(.fresher, on: day(23))
        let records = [
            DeloadRecord(start: day(15), days: 7, followUp: first),
            DeloadRecord(start: day(45), days: 7, forLifeStress: true, followUp: .init(acceptedOn: day(45)))
        ]
        let training = TrainingRecord(
            sessions: [session(14, reps: 8, reduced: false), session(16, reps: 5, reduced: true),
                       session(23, reps: 9, reduced: false), session(44, reps: 8, reduced: false),
                       session(46, reps: 5, reduced: true), session(53, reps: 7, reduced: false)],
            exercises: [exercise], settings: [:]
        )
        let now = day(55).startDate(in: calendar)
        let summary = DeloadReturnSummary.assess(records: records, training: training, now: now, calendar: calendar)
        let lift = try #require(summary.lifts.first)
        #expect(lift.name == "Squat" && lift.result.improved == 1 && lift.result.worse == 1)
        #expect(summary.weeks.count == 2 && summary.weeks[0].record.followUp?.answer == .fresher)
        #expect(summary.weeks[0].logged.workingSets == 1)
        #expect(summary.weeks[0].reference?.workingSets == 1)
        #expect(summary.weeks[1].record.followUp?.answer == nil)
        #expect(DeloadReturnSummary.assess(records: [records[0]], training: training, now: now,
                                           calendar: calendar).lifts.isEmpty)
    }
    @Test func unmatchedStrengthRecordingPreventsFirstReturnComparison() {
        let records = [15, 45].map {
            DeloadRecord(start: day($0), days: 7, followUp: .init(acceptedOn: day($0)))
        }
        let sessions = [
            session(14, reps: 8, reduced: false), session(16, reps: 5, reduced: true),
            session(23, reps: 9, reduced: false), session(44, reps: 8, reduced: false),
            session(46, reps: 5, reduced: true), session(53, reps: 7, reduced: false)
        ]
        let recording = RecordedStrengthActivity(
            id: "unlogged", source: .garmin, startedAt: day(22).startDate(in: calendar), durationSeconds: 1800
        )
        let training = TrainingRecord(sessions: sessions, exercises: [exercise], settings: [:], recordings: [recording])
        let summary = DeloadReturnSummary.assess(
            records: records, training: training, now: day(55).startDate(in: calendar), calendar: calendar
        )
        #expect(summary.lifts.isEmpty)
    }

    @Test func loggedReductionDistinguishesLowerEqualHigherAndUnknown() throws {
        let records = [15, 45].map {
            DeloadRecord(start: day($0), days: 7, followUp: .init(acceptedOn: day($0)))
        }
        for (sets, expected) in [(2, 50.0), (4, 0.0), (6, -50.0)] {
            let sessions = [
                session(14, reps: 8, reduced: false, sets: 4), session(16, reps: 5, reduced: true, sets: sets),
                session(23, reps: 9, reduced: false), session(44, reps: 8, reduced: false),
                session(46, reps: 5, reduced: true), session(53, reps: 7, reduced: false)
            ]
            func summary(_ sessions: [StrengthSession]) -> DeloadReturnSummary {
                DeloadReturnSummary.assess(
                    records: records, training: .init(sessions: sessions, exercises: [exercise], settings: [:]),
                    now: day(55).startDate(in: calendar), calendar: calendar
                )
            }
            #expect(summary(sessions).weeks.first?.loggedReduction == expected)
            let unmatched = sessions + [session(10, reps: 8, reduced: false)]
            #expect(summary(unmatched).weeks.first?.loggedReduction == nil)
        }
    }

    @Test func missingReturnStillShowsLoggedWeekAndFeedback() {
        var feedback = DeloadFollowUp(acceptedOn: day(75))
        feedback.record(.fresher, on: day(83))
        let records = [
            DeloadRecord(start: day(15), days: 7, followUp: .init(acceptedOn: day(15))),
            DeloadRecord(start: day(45), days: 7, followUp: .init(acceptedOn: day(45))),
            DeloadRecord(start: day(75), days: 7, followUp: feedback)
        ]
        let training = TrainingRecord(
            sessions: [session(14, reps: 8, reduced: false), session(16, reps: 5, reduced: true),
                       session(23, reps: 9, reduced: false), session(44, reps: 8, reduced: false),
                       session(46, reps: 5, reduced: true), session(53, reps: 7, reduced: false),
                       session(74, reps: 8, reduced: false), session(76, reps: 5, reduced: true),
                       session(86, reps: 9, reduced: false)],
            exercises: [exercise], settings: [:], recordings: [
                .init(id: "unknown", source: .garmin, startedAt: day(84).startDate(in: calendar), durationSeconds: 1800)
            ]
        )
        let summary = DeloadReturnSummary.assess(
            records: records, training: training, now: day(90).startDate(in: calendar), calendar: calendar
        )
        #expect(summary.lifts.first?.result.missing == 1)
        #expect(summary.weeks.count == 3)
        #expect(summary.weeks.last?.record.followUp?.answer == .fresher)
    }
}
