import Analytics
import Domain
import Foundation
import Testing

struct FuellingPatternTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let today = CalendarDay(year: 2026, month: 12, day: 11)

    @Test func threeSignalsReturnReasonsAndHeuristicEvidence() {
        let result = evaluate()
        #expect(result?.reasons == [.bodyMassDecline, .lowEnergy, .flatOrFallingPerformance])
        #expect(result?.evidence == EvidenceReference(key: "fuelling-pattern-cue", level: .heuristic))
        #expect(result?.unavailable.contains(.persistentHRVDeviation) == true)
    }

    @Test func missingMassOptOutAndOnlyTwoSignalsSuppress() {
        #expect(evaluate(readings: []) == nil)
        #expect(evaluate(enabled: false) == nil)
        #expect(evaluate(performance: .improving) == nil)
        #expect(evaluate(checkIns: []) == nil)
        #expect(evaluate(performance: .insufficientEvidence) == nil)
    }

    @Test func intentionalDietHidesMassButOtherSignalsCanStillCount() {
        #expect(evaluate(intentionalChangeUntil: today) == nil)
        let result = evaluate(hrv: hrv(), intentionalChangeUntil: today)
        #expect(result?.reasons == [.lowEnergy, .flatOrFallingPerformance, .persistentHRVDeviation])
        #expect(evaluate(intentionalChangeUntil: shifted(-1))?.reasons.contains(.bodyMassDecline) == true)
        #expect(evaluate(readings: [], hrv: hrv(), intentionalChangeUntil: today) == nil)
    }

    @Test func persistenceNeedsBothFortnightsAndUniqueDays() {
        let recent = (-13...0).map { CheckIn(day: shifted($0), energy: 1) }
        #expect(evaluate(checkIns: recent) == nil)
        let duplicates = Array(repeating: CheckIn(day: today, energy: 1), count: 28)
        #expect(evaluate(checkIns: duplicates) == nil)
        let outOfWindow = [-28, -29, 1, 2].map { CheckIn(day: shifted($0), energy: 1) }
        #expect(evaluate(checkIns: outOfWindow) == nil)
        let invalid = [-27, -14, -13, 0].map { CheckIn(day: shifted($0), energy: 0) }
        #expect(evaluate(checkIns: invalid) == nil)
        #expect(evaluate(hrv: hrv().filter { $0.day >= shifted(-13) }, performance: .improving) == nil)
        #expect(evaluate(hrv: hrv(), performance: .improving)?.reasons.contains(.persistentHRVDeviation) == true)
    }

    @Test func normalEnergyConflictsAndSparseHRVDoNotCreateSignals() {
        let normal = [-27, -14, -13, 0].map { CheckIn(day: shifted($0), energy: 5) }
        #expect(evaluate(checkIns: normal) == nil)
        let mixed = [-27, -14, -13, 0].flatMap {
            [CheckIn(day: shifted($0), energy: 1), CheckIn(day: shifted($0), energy: 5)]
        }
        #expect(evaluate(checkIns: mixed) == nil)
        let sparse = [-27, -14, -13, 0].map { FuellingPattern.HRVDay(day: shifted($0), isDeviating: true) }
        #expect(evaluate(hrv: sparse, performance: .improving) == nil)
        let unavailable = (-27...0).map { FuellingPattern.HRVDay(day: shifted($0), isDeviating: nil) }
        #expect(evaluate(hrv: unavailable, performance: .improving) == nil)
        let stable = [-27, -14, -13, 0].map { BodyMassReading(day: shifted($0), kilograms: 80) }
        #expect(evaluate(readings: stable) == nil)
        #expect(evaluate(readings: stable, hrv: hrv())?.reasons.contains(.bodyMassDecline) == false)
    }

    @Test func cycleOffAndExclusionsNeverSupplyASignal() {
        let events = [-84, -56, -28].map { MenstrualEvent(day: shifted($0), isCycleStart: true) }
        for mode in [CycleTrackingMode.off, .hormonalContraception, .menopause] {
            let cycle = MenstrualRedFlags.History(mode: mode, events: events, coveredFrom: shifted(-100))
            #expect(evaluate(performance: .improving, cycle: cycle) == nil)
        }
        let cycle = MenstrualRedFlags.History(
            mode: .naturalCycle, events: events, coveredFrom: shifted(-100), exclusions: [.pregnancy]
        )
        #expect(evaluate(performance: .improving, cycle: cycle) == nil)
    }

    @Test func overdueCycleSuppliesThirdSignalButRedFlagEscalates() {
        let cycle = MenstrualRedFlags.History(
            mode: .naturalCycle,
            events: [-95, -67, -39].map { MenstrualEvent(day: shifted($0), isCycleStart: true) },
            coveredFrom: shifted(-100)
        )
        #expect(evaluate(performance: .improving, cycle: cycle)?.reasons.contains(.irregularCycle) == true)
        let absent = MenstrualRedFlags.History(mode: .naturalCycle, events: [], coveredFrom: shifted(-100))
        #expect(evaluate(cycle: absent) == nil)
        #expect(MenstrualRedFlags.evaluate(absent, on: today, calendar: calendar).contains(.absentPeriods))
    }

    private func shifted(_ days: Int) -> CalendarDay { today.adding(days: days, calendar: calendar) }

    private func hrv() -> [FuellingPattern.HRVDay] {
        (-27...0).map { .init(day: shifted($0), isDeviating: true) }
    }

    private func evaluate(
        enabled: Bool = true, readings: [BodyMassReading]? = nil, checkIns: [CheckIn]? = nil,
        hrv: [FuellingPattern.HRVDay] = [], performance: PerformanceTrend.Label = .withinVariability,
        cycle: MenstrualRedFlags.History? = nil, intentionalChangeUntil: CalendarDay? = nil
    ) -> FuellingPattern.Result? {
        let mass = [-27, -14, -13, 0].map {
            BodyMassReading(day: shifted($0), kilograms: $0 < -13 ? 80 : 78)
        }
        let answers = [-27, -14, -13, 0].map { CheckIn(day: shifted($0), energy: 2) }
        return FuellingPattern.evaluate(
            enabled: enabled, readings: readings ?? mass, checkIns: checkIns ?? answers, hrv: hrv,
            performance: performance, cycle: cycle, intentionalChangeUntil: intentionalChangeUntil,
            on: today, calendar: calendar
        )
    }
}
