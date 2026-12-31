import Analytics
import Domain
import Testing

@Suite("Cycle length distribution")
struct CycleLengthDistributionTests {
    private typealias Fixture = CycleFixture
    private let age = CycleAge(birthYear: CycleFixture.birthYear(age: 30), year: CycleFixture.today.year)

    private func total(_ distribution: CycleLengthDistribution) -> Double {
        CycleLengthDistribution.lengths.reduce(0) { $0 + distribution.probability(of: $1) }
    }

    @Test func itSumsToOneAndPeaksAtTheMedian() throws {
        let distribution = try #require(CycleLengthDistribution(lengths: [28, 30, 29], age: age))
        #expect(abs(total(distribution) - 1) < 1e-9)
        #expect(distribution.probability(of: 29) > distribution.probability(of: 27))
        #expect(abs(distribution.probability(of: 27) - distribution.probability(of: 31)) < 1e-9)
        #expect(distribution.probability(of: 9) == 0)
        #expect(distribution.probability(of: 91) == 0)
    }

    /// The 10th and 90th percentiles of whole days from 10, so the lower end sits above the S5 one when the
    /// history is short.
    @Test(arguments: [([28], 20...37), ([28, 30, 29], 24...34), (Array(repeating: 28, count: 6), 24...32)])
    func theShownRangeIsTheTenthToNinetiethPercentile(lengths: [Int], expected: ClosedRange<Int>) throws {
        let distribution = try #require(CycleLengthDistribution(lengths: lengths, age: age))
        #expect(distribution.shownDays == expected)
    }

    @Test func elapsedDaysGetNoProbability() throws {
        let distribution = try #require(CycleLengthDistribution(lengths: [28, 30, 29], age: age))
        let later = try #require(distribution.conditioned(onCycleDay: 31))
        #expect((10..<31).allSatisfy { later.probability(of: $0) == 0 })
        #expect(later.probability(of: 31) > 0)
        #expect(abs(total(later) - 1) < 1e-9)
        #expect(later.shownDays.lowerBound >= 31)
        #expect(distribution.conditioned(onCycleDay: 91) == nil)
    }

    private func predict(daysSinceStart: Int, lengths: [Int] = [28, 30, 29]) -> NextPeriodPrediction.Result {
        CycleLengthDistribution.predict(
            history: Fixture.history(lengths, lastStart: -daysSinceStart), birthYear: Fixture.birthYear(age: 30),
            mode: .naturalCycle, calendar: Fixture.calendar
        )
    }

    @Test func theRangeMovesForwardThenTurnsLate() throws {
        guard case .range(let dayOne) = predict(daysSinceStart: 0) else { Issue.record("range"); return }
        guard case .range(let onTheUpperDay) = predict(daysSinceStart: dayOne.days.upperBound) else {
            Issue.record("range on the upper day")
            return
        }
        #expect(onTheUpperDay.days.lowerBound > dayOne.days.upperBound)
        guard case .late(let passed) = predict(daysSinceStart: dayOne.days.upperBound + 1) else {
            Issue.record("late")
            return
        }
        #expect(passed.days == dayOne.days)
    }

    @Test func cycleDayNinetyIsLate() {
        // One very long length keeps the upper day of cycle day 1 past 89 days.
        guard case .late = predict(daysSinceStart: 89, lengths: [85]) else { Issue.record("late"); return }
        guard case .range = predict(daysSinceStart: 88, lengths: [85]) else { Issue.record("range"); return }
    }

    @Test func itSharesTheExclusionsOfTheRange() {
        #expect(predict(daysSinceStart: 0, lengths: []) == .unavailable(.noCompleteCycle))
        let history = Fixture.history([28])
        let result = { (birthYear: Int, mode: CycleTrackingMode, paused: Bool, history: CycleHistory) in
            CycleLengthDistribution.predict(
                history: history, birthYear: birthYear, mode: mode, pregnancyOrBreastfeeding: paused,
                calendar: Fixture.calendar
            )
        }
        #expect(result(1976, .naturalCycle, false, history) == .unavailable(.fromAge50))
        #expect(result(1996, .menopause, false, history) == .unavailable(.notNaturalCycle))
        #expect(result(1996, .naturalCycle, true, history) == .unavailable(.notNaturalCycle))
        let incomplete = Fixture.history([28], isComplete: false)
        #expect(result(1996, .naturalCycle, false, incomplete) == .unavailable(.incompleteData))
    }
}
