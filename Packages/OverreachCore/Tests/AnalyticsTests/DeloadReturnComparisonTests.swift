import Analytics
import Domain
import Foundation
import Testing

@Suite("Repeated deload returns")
struct DeloadReturnComparisonTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let start = CalendarDay(year: 2026, month: 8, day: 1)
    private let lift = UUID()

    private func day(_ offset: Int) -> CalendarDay { start.adding(days: offset, calendar: calendar) }

    private func session(_ offset: Int, reps: Int, reduced: Bool = false, targetReps: Int = 8) -> StrengthSession {
        let date = day(offset).startDate(in: calendar)
        var target = RecordedExerciseTarget(
            sets: [.init(weightKg: 60, reps: targetReps, targetRPE: 7)], unavailableSetIndices: []
        )
        target.isReducedDay = reduced
        return StrengthSession(
            name: "Lift", startedAt: date, endedAt: date.addingTimeInterval(3600),
            entries: [.init(exerciseID: lift, sets: [.init(weightKg: 60, reps: reps)],
                            recordedStrengthTarget: target)]
        )
    }

    private func record(_ offset: Int) -> DeloadRecord {
        .init(start: day(offset), days: 7, followUp: .init(acceptedOn: day(offset)))
    }

    private func compare(_ records: [DeloadRecord], _ sessions: [StrengthSession],
                         checkIns: [CheckIn] = []) -> [DeloadReturnComparison.Result] {
        DeloadReturnComparison.compare(records: records, sessions: sessions, checkIns: checkIns,
                                       assistedExerciseIDs: [],
                                       through: day(120).startDate(in: calendar), calendar: calendar)
    }

    @Test func repeatedReturnsCountDirectionsAndMissingWithoutReusingSessions() throws {
        let records = [record(35), record(60), record(85), record(110)]
        let sessions = [session(34, reps: 8), session(36, reps: 5, reduced: true), session(43, reps: 9),
                        session(59, reps: 8), session(61, reps: 5, reduced: true), session(68, reps: 8),
                        session(84, reps: 8), session(86, reps: 5, reduced: true), session(93, reps: 6),
                        session(109, reps: 8), session(111, reps: 5, reduced: true)]
        let result = try #require(compare(records, sessions).first)
        #expect(result.eligible && result.matched == 3)
        #expect(result.improved == 1 && result.unchanged == 1 && result.worse == 1 && result.missing == 1)
        #expect(compare([record(35)], sessions).first?.eligible == false)
    }

    @Test func absenceIllnessReducedAndChangedTargetsCannotSupplyFullReturns() throws {
        let unconfirmed = DeloadRecord(start: day(35), days: 7)
        #expect(compare([unconfirmed], [session(34, reps: 8), session(43, reps: 9)]).isEmpty)
        let sessions = [session(34, reps: 8), session(36, reps: 5, reduced: true), session(43, reps: 9, reduced: true),
                        session(44, reps: 9, targetReps: 10), session(45, reps: 10)]
        let result = try #require(compare([record(35)], sessions).first)
        #expect(result.matched == 0 && result.missing == 1)
        #expect(compare([record(35)], sessions, checkIns: [.init(day: day(37), isSick: true)]).isEmpty)
        #expect(compare([record(35)], []).isEmpty)
        #expect(compare([record(35)], [session(34, reps: 8), session(43, reps: 9)]).isEmpty)
    }

    @Test func reducedTargetsRequireAValidLinkedLoggedSet() {
        let baseline = session(34, reps: 8)
        let full = session(43, reps: 9)
        var reduced = session(36, reps: 5, reduced: true)
        reduced.entries[0].recordedStrengthTarget?.performedSetIDs = [0: UUID()]
        #expect(compare([record(35)], [baseline, reduced, full]).isEmpty)
        let setID = reduced.entries[0].sets[0].id
        reduced.entries[0].recordedStrengthTarget?.performedSetIDs = [0: setID]
        reduced.entries[0].sets[0].reps = nil
        #expect(compare([record(35)], [baseline, reduced, full]).isEmpty)
        reduced.entries[0].sets[0].reps = 5
        reduced.entries[0].sets[0].weightKg = nil
        #expect(compare([record(35)], [baseline, reduced, full]).isEmpty)
        reduced.entries[0].sets[0].weightKg = 60
        reduced.entries[0].sets[0].reps = 8
        #expect(compare([record(35)], [baseline, reduced, full]).isEmpty)
        reduced.entries[0].sets[0].reps = 5
        reduced.entries[0].sets.append(.init(weightKg: 100, reps: 20))
        #expect(compare([record(35)], [baseline, reduced, full]).isEmpty)
        reduced.entries[0].sets.removeLast()
        #expect(DeloadReturnComparison.compare(
            records: [record(35)], sessions: [baseline, reduced, full], assistedExerciseIDs: [lift],
            through: day(120).startDate(in: calendar), calendar: calendar
        ).isEmpty)
        #expect(compare([record(35)], [baseline, reduced, full]).first?.matched == 1)
    }

    @Test func unconfirmedBreakCannotBridgeAComparison() {
        let baseline = session(34, reps: 8)
        let reduced = session(36, reps: 5, reduced: true)
        let full = session(50, reps: 9)
        let unconfirmed = DeloadRecord(start: day(43), days: 7)
        let result = compare([record(35), unconfirmed], [baseline, reduced, full]).first
        #expect(result?.matched == 0 && result?.missing == 1)
        let earlier = DeloadRecord(start: day(25), days: 7)
        #expect(compare([earlier, record(35)], [session(24, reps: 8), reduced, full]).isEmpty)
    }
}
