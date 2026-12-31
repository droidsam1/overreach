import Domain
import Foundation
import PresentationKit
import Testing
import TrainingServices
import TodayPresentation

@Suite("Deload return card")
struct DeloadReturnCardTests {
    @Test func showsRepeatedReturnsWithLimitations() throws {
        let calendar = Calendar(identifier: .gregorian)
        let start = CalendarDay(year: 2026, month: 10, day: 1)
        func day(_ offset: Int) -> CalendarDay { start.adding(days: offset, calendar: calendar) }
        let exercise = Exercise(name: "Squat", primaryMuscles: [.quadriceps], equipment: .barbell)
        func session(_ offset: Int, reduced: Bool, reps: Int) -> StrengthSession {
            let date = day(offset).startDate(in: calendar)
            var target = RecordedExerciseTarget(
                sets: [.init(weightKg: 60, reps: 8, targetRPE: 7)], unavailableSetIndices: []
            )
            target.isReducedDay = reduced
            return StrengthSession(
                name: "Legs", startedAt: date, endedAt: date.addingTimeInterval(3600),
                entries: [.init(exerciseID: exercise.id, sets: [.init(weightKg: 60, reps: reps)],
                                recordedStrengthTarget: target)]
            )
        }
        let records = [15, 45].map {
            DeloadRecord(start: day($0), days: 7, followUp: .init(acceptedOn: day($0)))
        }
        let training = TrainingRecord(
            sessions: [session(14, reduced: false, reps: 8), session(16, reduced: true, reps: 5),
                       session(23, reduced: false, reps: 9), session(44, reduced: false, reps: 8),
                       session(46, reduced: true, reps: 5), session(53, reduced: false, reps: 7)],
            exercises: [exercise], settings: [:]
        )
        let assessment = try #require(DeloadFollowThroughAssessment.assess(
            profile: AthleteProfile(deloads: records), training: training, familiarStrengthDue: true,
            now: day(55).startDate(in: calendar), calendar: calendar
        ))
        let card = DeloadFollowUpCard(
            assessment, format: Format(locale: Locale(identifier: "en_US")), calendar: calendar
        )
        #expect(card.details.contains { $0.contains("Squat returns") && $0.contains("2 matched") })
        #expect(card.details.contains { $0.contains("cannot show that a deload caused") })
    }
}
