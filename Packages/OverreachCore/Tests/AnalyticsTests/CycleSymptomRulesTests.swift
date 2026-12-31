import Analytics
import Domain
import Foundation
import Testing

@Suite("Cycle symptoms in the rules")
struct CycleSymptomRulesTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()
    private let today = CalendarDay(year: 2026, month: 11, day: 20)

    private func readiness(_ symptoms: CycleSymptoms?, checkIn: CheckIn? = nil) -> Readiness {
        ReadinessRules.readiness(
            today: today, history: [], checkIn: checkIn, calendar: calendar, cycleSymptoms: symptoms
        )
    }

    @Test func crampsAndHeadacheTurnADayWithoutDataAmber() {
        #expect(readiness(CycleSymptoms(cramps: 2)).level == .amber)
        #expect(readiness(CycleSymptoms(cramps: 2)).reasons == [.cycleCramps])
        #expect(readiness(CycleSymptoms(headache: 3)).reasons == [.cycleHeadache])
    }

    @Test func mildSymptomsAndBloatingChangeNothing() {
        #expect(readiness(CycleSymptoms(cramps: 1, fatigue: 1, headache: 1, bloating: 3)).level == .unknown)
    }

    @Test func painNeverMakesTheDayRed() {
        let tired = CheckIn(day: today, soreness: 3)
        let result = readiness(CycleSymptoms(cramps: 3, headache: 3), checkIn: tired)
        #expect(result.level == .amber)
    }

    @Test func fatigueCountsAsLowEnergyAndIsNotCountedTwice() {
        #expect(readiness(CycleSymptoms(fatigue: 2)).reasons == [.unusualFatigue])
        let low = readiness(CycleSymptoms(fatigue: 2), checkIn: CheckIn(day: today, energy: 1))
        #expect(low.reasons == [.lowEnergy(score: 1)])
    }

    @Test func warningSignsKeepPrecedence() {
        let checkIn = CheckIn(day: today, isSick: true)
        #expect(readiness(CycleSymptoms(cramps: 3), checkIn: checkIn).reasons == [.markedSick])
    }

    @Test func aMissOnASymptomDayDoesNotCountTowardsAStall() {
        let settings = ProgressionSettings(scheme: .linearLoad(sets: 3, reps: 5, targetRPE: 8), incrementKg: 2.5)
        let start = today.adding(days: -30, calendar: calendar).startDate(in: calendar)
        let history = (0..<5).map { index in
            ExerciseExposure(
                date: start.addingTimeInterval(Double(index) * 4 * 86_400),
                sets: (0..<3).map { _ in WorkoutSet(weightKg: 100, reps: index < 2 ? 5 : 3, rpe: 9) }
            )
        }
        let missed = Set(history.suffix(3).map { CalendarDay($0.date, calendar: calendar) })
        let counted = StallDetection.facts(history: history, settings: settings, calendar: calendar)
        let ignored = StallDetection.facts(
            history: history, settings: settings, symptomDays: missed, calendar: calendar
        )
        #expect((counted?.misses ?? 0) >= 2)
        #expect(ignored?.misses == 0)
    }
}
