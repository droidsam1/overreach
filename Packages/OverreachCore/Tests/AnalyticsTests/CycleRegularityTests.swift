import Analytics
import Domain
import Testing

@Suite("Cycle regularity")
struct CycleRegularityTests {
    private typealias Fixture = CycleFixture

    private func assess(
        _ lengths: [Int], age: Int? = 30, mode: CycleTrackingMode = .naturalCycle, paused: Bool = false
    ) -> CycleRegularity.Summary {
        CycleRegularity.assess(
            history: Fixture.history(lengths), birthYear: age.map(Fixture.birthYear), mode: mode,
            pregnancyOrBreastfeeding: paused, calendar: Fixture.calendar
        )
    }

    @Test(arguments: [17, 46])
    func noLabelUnder18OrOver45(age: Int) {
        #expect(assess([28, 28, 28], age: age) == .notApplicable)
    }

    /// A spread of 9 days: regular at 18–25, 42–45 and unknown ages, not at 26–41.
    @Test(arguments: [(18, true), (25, true), (26, false), (41, false), (42, true), (45, true)])
    func spreadOfNineDays(age: Int, regular: Bool) {
        #expect(assess([26, 35, 30], age: age) == (regular ? .regular : .irregular([.variableLength])))
    }

    @Test(arguments: [(7, true), (8, false)])
    func spreadFrom26To41(spread: Int, regular: Bool) {
        #expect(assess([26, 26 + spread, 28]) == (regular ? .regular : .irregular([.variableLength])))
    }

    @Test(arguments: [(9, true), (10, false)])
    func spreadAtAnUnknownAge(spread: Int, regular: Bool) {
        #expect(assess([25, 25 + spread, 28], age: nil) == (regular ? .regular : .irregular([.variableLength])))
    }

    @Test(arguments: [(23, false), (24, true), (38, true), (39, false)])
    func lengthsFrom24To38(length: Int, regular: Bool) {
        #expect(assess([length, length, length]) == (regular ? .regular : .irregular([.lengthOutOfRange])))
    }

    @Test(arguments: [(8, CycleRegularity.Summary.regular), (9, .irregular([.longBleeding]))])
    func bleedingOverEightDays(days: Int, expected: CycleRegularity.Summary) {
        let starts = Fixture.starts([28, 28, 28], lastStart: -20)
        let history = CycleHistory(
            events: Fixture.bleeding(starts.dropLast()) + Fixture.bleeding(-20..<(-20 + days)),
            on: Fixture.today, calendar: Fixture.calendar
        )
        #expect(CycleRegularity.assess(
            history: history, birthYear: Fixture.birthYear(age: 30), mode: .naturalCycle, calendar: Fixture.calendar
        ) == expected)
    }

    @Test func needsThreeUsableLengths() {
        #expect(assess([28, 28]) == .notEnoughData)
        #expect(assess([28, 28, 70]) == .notEnoughData)
    }

    @Test func onlyForANaturalCycleThatIsNotPaused() {
        #expect(assess([28, 28, 28], mode: .hormonalContraception) == .notApplicable)
        #expect(assess([28, 28, 28], paused: true) == .notApplicable)
    }
}
