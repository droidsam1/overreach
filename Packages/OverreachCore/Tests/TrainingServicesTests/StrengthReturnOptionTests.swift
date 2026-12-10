import Domain
import Foundation
import Testing
import TrainingServices

struct StrengthReturnOptionTests {
    private let day = CalendarDay(year: 2026, month: 12, day: 1)

    private func session(daysAgo: Int) -> StrengthSession {
        StrengthSession(name: "Lift", startedAt: day.adding(days: -daysAgo).startDate(),
                        entries: [.init(exerciseID: UUID(), sets: [.init(weightKg: 50, reps: 6, rpe: 8)])])
    }

    @Test func offersOnlyForAnOngoingStrengthBreakAndSuppressesIllness() {
        var record = TrainingRecord(sessions: [session(daysAgo: 21)], exercises: [], settings: [:], runs: [])
        #expect(StrengthReturnOption.daysOff(record: record, profile: AthleteProfile(), today: day) == 21)
        record.checkIns = [.init(day: day, isSick: true)]
        #expect(StrengthReturnOption.daysOff(record: record, profile: AthleteProfile(), today: day) == nil)
        record.checkIns = []
        record.sessions.append(session(daysAgo: 1))
        #expect(StrengthReturnOption.daysOff(record: record, profile: AthleteProfile(), today: day) == nil)
    }

    @Test func aShortBreakOrNoKnownStrengthHistoryDoesNotInferADose() {
        let short = TrainingRecord(sessions: [session(daysAgo: 7)], exercises: [], settings: [:], runs: [])
        #expect(StrengthReturnOption.daysOff(record: short, profile: AthleteProfile(), today: day) == nil)
        let empty = TrainingRecord(sessions: [], exercises: [], settings: [:], runs: [])
        #expect(StrengthReturnOption.daysOff(record: empty, profile: AthleteProfile(), today: day) == nil)
    }

    @Test func watchRecordedLiftingEndsTheStrengthBreak() {
        var record = TrainingRecord(sessions: [session(daysAgo: 21)], exercises: [], settings: [:], runs: [])
        record.recordings = [.init(id: "watch", source: .garmin, startedAt: day.adding(days: -2).startDate(),
                                   durationSeconds: 1_800)]
        #expect(StrengthReturnOption.daysOff(record: record, profile: AthleteProfile(), today: day) == nil)
    }
}
