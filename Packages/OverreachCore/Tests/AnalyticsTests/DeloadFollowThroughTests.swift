import Analytics
import Domain
import Foundation
import Testing

@Suite("Deload follow-through describes logs")
struct DeloadFollowThroughTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let start = CalendarDay(year: 2026, month: 12, day: 1)

    @Test func eligibilityRequiresNewAcceptanceAndExpires() {
        var record = DeloadRecord(start: start, days: 7)
        let end = start.adding(days: 7, calendar: calendar)
        #expect(!DeloadFollowThrough.eligible(record, today: end, calendar: calendar))
        record.followUp = DeloadFollowUp(acceptedOn: start)
        #expect(!DeloadFollowThrough.eligible(record, today: start, calendar: calendar))
        #expect(DeloadFollowThrough.eligible(record, today: end, calendar: calendar))
        #expect(!DeloadFollowThrough.eligible(
            record, today: end.adding(days: 14, calendar: calendar), calendar: calendar
        ))
        record.followUp?.record(.skipped, on: end)
        #expect(!DeloadFollowThrough.eligible(record, today: end, calendar: calendar))
    }

    @Test func duplicatesWarmupsAndInvalidEffortNeverInflateCoverage() {
        let sets = [WorkoutSet(kind: .warmup, rpe: 2), WorkoutSet(rpe: 7), WorkoutSet(),
                    WorkoutSet(rpe: .nan), WorkoutSet(rpe: 11)]
        let entry = ExerciseEntry(exerciseID: UUID(), sets: sets + [sets[1]])
        let session = StrengthSession(name: "Lift", startedAt: start.startDate(in: calendar), entries: [entry])
        let dose = DeloadFollowThrough.dose(
            sessions: [session, session], range: start..<start.adding(days: 7, calendar: calendar), calendar: calendar
        )
        #expect(dose.sessions == 1)
        #expect(dose.workingSets == 4)
        #expect(dose.setsWithEffort == 1)
        #expect(dose.averageRPE == 7)
        let unknown = DeloadFollowThrough.dose(
            sessions: [], range: start..<start.adding(days: 7, calendar: calendar), calendar: calendar
        )
        #expect(unknown.averageRPE == nil)
    }
}
