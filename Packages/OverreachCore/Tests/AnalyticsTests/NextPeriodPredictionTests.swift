import Analytics
import Domain
import Testing

@Suite("Next period range")
struct NextPeriodPredictionTests {
    private typealias Fixture = CycleFixture

    private func forecast(
        _ history: CycleHistory, age: Int? = 30, mode: CycleTrackingMode = .naturalCycle, paused: Bool = false
    ) -> NextPeriodPrediction.Forecast {
        NextPeriodPrediction.predict(
            history: history, birthYear: age.map(Fixture.birthYear), mode: mode, pregnancyOrBreastfeeding: paused,
            calendar: Fixture.calendar
        )
    }

    struct Row: Sendable {
        let lengths: [Int]
        let age: Int
        let range: ClosedRange<Int>
        let widened: ClosedRange<Int>
    }

    @Test(arguments: [
        Row(lengths: [28], age: 30, range: 18...38, widened: 14...42),
        Row(lengths: [28, 30, 29], age: 30, range: 23...35, widened: 20...38),
        Row(lengths: [26, 35, 29, 31, 28, 33], age: 22, range: 23...37, widened: 20...40)
    ])
    func specTable(row: Row) {
        let age = CycleAge(birthYear: Fixture.birthYear(age: row.age), year: Fixture.today.year)
        #expect(NextPeriodPrediction.days(lengths: row.lengths, age: age) == row.range)
        #expect(NextPeriodPrediction.days(lengths: row.lengths, age: age, widened: true) == row.widened)
    }

    @Test(arguments: [(25, 16...40), (26, 18...38), (41, 18...38), (42, 16...40)])
    func thePriorIsNarrowerFrom26To41(age: Int, range: ClosedRange<Int>) {
        let cycleAge = CycleAge(birthYear: Fixture.birthYear(age: age), year: Fixture.today.year)
        #expect(NextPeriodPrediction.days(lengths: [28], age: cycleAge) == range)
        #expect(NextPeriodPrediction.days(lengths: [28], age: nil) == 16...40)
    }

    @Test func theRangeCountsFromTheLastStart() throws {
        let result = forecast(Fixture.history([28])).result
        guard case .range(let range) = result else { Issue.record("expected a range"); return }
        #expect(range.days == 18...38)
        #expect(range.dates == Fixture.day(13)...Fixture.day(33))
        #expect(!range.isWidened)
    }

    @Test(arguments: [(38, false), (39, true)])
    func lateOnlyAfterTheUpperDay(daysSinceStart: Int, late: Bool) {
        let result = forecast(Fixture.history([28], lastStart: -daysSinceStart)).result
        switch result {
        case .late: #expect(late)
        case .range: #expect(!late)
        case .unavailable: Issue.record("expected a range")
        }
    }

    @Test func noRangeWithoutALength() {
        #expect(forecast(Fixture.history([])).result == .unavailable(.noCompleteCycle))
    }

    @Test func noRangeFromFifty() {
        // The age-50 limit subtracts the birth year only: born 1976 counts as 50 in 2026, born 1977 does not.
        let history = Fixture.history([28])
        let fifty = NextPeriodPrediction.predict(
            history: history, birthYear: 1976, mode: .naturalCycle, calendar: Fixture.calendar
        )
        #expect(fifty.result == .unavailable(.fromAge50))
        let younger = NextPeriodPrediction.predict(
            history: history, birthYear: 1977, mode: .naturalCycle, calendar: Fixture.calendar
        )
        #expect(younger.result != .unavailable(.fromAge50))
    }

    @Test(arguments: [
        CycleTrackingMode.off, .hormonalContraception, .menopause, .pregnancy, .postpartum
    ])
    func noRangeOutsideANaturalCycle(mode: CycleTrackingMode) {
        #expect(forecast(Fixture.history([28]), mode: mode).result == .unavailable(.notNaturalCycle))
    }

    @Test func noRangeWhenPausedOrIncomplete() {
        #expect(forecast(Fixture.history([28]), paused: true).result == .unavailable(.notNaturalCycle))
        #expect(forecast(Fixture.history([28], isComplete: false)).result == .unavailable(.incompleteData))
    }

    // MARK: Scoring and widening

    /// Twelve scored cycles follow the first length: `hits` of them at 28 days, the others far outside.
    private func scored(_ lengths: [Int]) -> NextPeriodPrediction.Score {
        NextPeriodPrediction.score(history: Fixture.history(lengths), birthYear: Fixture.birthYear(age: 30))
    }

    @Test func nothingIsScoredFromOneLength() {
        #expect(scored([28]) == NextPeriodPrediction.score(history: Fixture.history([]), birthYear: nil))
    }

    @Test func steadyCyclesHitAndStayNarrow() {
        let score = scored(Array(repeating: 28, count: 15))
        #expect(score.scored == 12)
        #expect(score.recentHits == 12)
        #expect(!score.isWidened)
    }

    /// Blocks of four short and four long cycles: the range learnt from the last six keeps missing. The first
    /// thirteen give twelve scored predictions with five hits.
    private var swinging: [Int] {
        Array([[24, 24, 24, 24, 37, 37, 37, 37], [24, 24, 24, 24, 37]].joined())
    }

    @Test func wideningStartsAtTwelveScoredWithSixHitsOrFewerAndStopsFromEight() {
        let eleven = scored(Array(swinging.dropLast()))
        #expect(eleven.scored == 11)
        #expect(!eleven.isWidened)
        let twelve = scored(swinging)
        #expect(twelve.scored == 12)
        #expect(twelve.recentHits == 5)
        #expect(twelve.isWidened)
        let settled = scored(swinging + Array(repeating: 37, count: 12))
        #expect(settled.recentHits == 10)
        #expect(!settled.isWidened)
    }

    private func days(_ runs: [(length: Int, times: Int)]) -> [Int] {
        runs.flatMap { Array(repeating: $0.length, count: $0.times) }
    }

    @Test func sixHitsWiden() {
        let score = scored(days([(24, 1), (37, 3), (24, 5), (37, 4)]))
        #expect(score.scored == 12 && score.recentHits == 6 && score.isWidened)
    }

    @Test func sevenHitsKeepTheState() {
        let narrow = scored(days([(24, 6), (37, 5), (24, 2)]))
        #expect(narrow.scored == 12 && narrow.recentHits == 7 && !narrow.isWidened)
        let wide = scored(days([(24, 1), (37, 3), (24, 5), (37, 5)]))
        #expect(wide.scored == 12 && wide.recentHits == 7 && wide.isWidened)
    }

    @Test func eightHitsStopTheWidening() {
        let before = days([(24, 2), (37, 6), (24, 5), (37, 1), (24, 1)])
        #expect(scored(before).isWidened)
        let score = scored(before + [24])
        #expect(score.scored == 12 && score.recentHits == 8 && !score.isWidened)
    }

    @Test func aWidenedRangeIsShown() {
        let history = Fixture.history(swinging, lastStart: 0)
        let forecast = forecast(history)
        #expect(forecast.score.isWidened)
        guard case .range(let range) = forecast.result else { Issue.record("expected a range"); return }
        #expect(range.isWidened)
        let age = CycleAge(birthYear: Fixture.birthYear(age: 30), year: Fixture.today.year)
        #expect(range.days == NextPeriodPrediction.days(lengths: history.usableRecentDays, age: age, widened: true))
    }

    @Test func aMissedLogIsNotScored() {
        let lengths = [28, 28, 28, 57, 28]
        #expect(scored(lengths).scored == 3)
    }
}
