import Analytics
import Domain
import Foundation
import Testing

struct MenstrualRedFlagsTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let today = CalendarDay(year: 2026, month: 12, day: 11)

    @Test func calendarMonthBoundariesRespectPreviousIrregularity() {
        let september = CalendarDay(year: 2026, month: 9, day: 11)
        #expect(evaluate(since: september).contains(.absentPeriods))
        #expect(evaluate(since: september.adding(days: 1, calendar: calendar)).isEmpty)
        #expect(evaluate(since: september, irregular: true).isEmpty)
        let june = CalendarDay(year: 2026, month: 6, day: 11)
        #expect(evaluate(since: june, irregular: true).contains(.absentPeriods))
        #expect(evaluate(since: june.adding(days: 1, calendar: calendar), irregular: true).isEmpty)
    }

    @Test func annualCountRequiresFullYearCoverageAndCountsPeriodsNotBleedingDays() {
        let year = CalendarDay(year: 2025, month: 12, day: 11)
        let starts = [-280, -200, -120, -20].map { today.adding(days: $0, calendar: calendar) }
        let bleeding = starts.flatMap { start in
            (0...4).map { MenstrualEvent(day: start.adding(days: $0, calendar: calendar)) }
        }
        #expect(evaluate(since: year, events: bleeding).contains(.fewerThanFivePeriods))
        #expect(!evaluate(since: year.adding(days: 1, calendar: calendar), events: bleeding)
            .contains(.fewerThanFivePeriods))
        let fifth = bleeding + [MenstrualEvent(day: today.adding(days: -60, calendar: calendar))]
        #expect(!evaluate(since: year, events: fifth).contains(.fewerThanFivePeriods))
    }

    @Test func repeatedLongCyclesRequireTwoCompletedCyclesOver35Days() {
        let start = today.adding(days: -100, calendar: calendar)
        func events(_ offsets: [Int]) -> [MenstrualEvent] {
            offsets.map { MenstrualEvent(day: start.adding(days: $0, calendar: calendar), isCycleStart: true) }
        }
        #expect(evaluate(since: start, events: events([0, 36, 72])).contains(.repeatedLongCycles))
        #expect(!evaluate(since: start, events: events([0, 35, 71])).contains(.repeatedLongCycles))
        #expect(!evaluate(since: start, events: events([0, 36])).contains(.repeatedLongCycles))
    }

    @Test func exclusionsAndDisabledTrackingSuppressEveryFlag() {
        let start = CalendarDay(year: 2025, month: 1, day: 1)
        let exclusions: [MenstrualRedFlags.Exclusion] = [
            .hormonalContraception, .pregnancy, .breastfeeding, .menopause,
        ]
        for exclusion in exclusions {
            #expect(evaluate(since: start, exclusions: [exclusion]).isEmpty)
        }
        for mode in [CycleTrackingMode.off, .hormonalContraception, .menopause] {
            #expect(evaluate(since: start, mode: mode).isEmpty)
        }
        #expect(evaluate(since: today.adding(days: 1, calendar: calendar)).isEmpty)
    }

    @Test func futureEventsCannotCancelAnAbsenceFlag() {
        let start = CalendarDay(year: 2026, month: 9, day: 11)
        let future = MenstrualEvent(day: today.adding(days: 1, calendar: calendar), isCycleStart: true)
        #expect(evaluate(since: start, events: [future]).contains(.absentPeriods))
        #expect(MenstrualRedFlags.evidence == EvidenceReference(key: "menstrual-red-flag", level: .limited))
    }

    private func evaluate(
        since start: CalendarDay, events: [MenstrualEvent] = [], irregular: Bool = false,
        mode: CycleTrackingMode = .naturalCycle, exclusions: Set<MenstrualRedFlags.Exclusion> = []
    ) -> [MenstrualRedFlags.Reason] {
        MenstrualRedFlags.evaluate(
            .init(
                mode: mode, events: events, coveredFrom: start,
                previouslyIrregular: irregular, exclusions: exclusions
            ),
            on: today, calendar: calendar
        )
    }
}
