import Domain
import Foundation
import PresentationKit
import Testing
import TrendsPresentation

/// The last day of the quarter compared by a read on 2026-09-21.
private let quarterEnd = CalendarDay(year: 2_026, month: 6, day: 30)

/// Boundary fixture for issue #1016: 12 earlier and 6 recent matched running pairs, with nothing recorded that
/// would let lifting or recovery be compared.
private struct History {
    var metrics: [DailyMetrics] = []
    var runs: [RunActivity] = []
    var checkIns: [CheckIn] = []
    var reports: [RunEffortReport] = []
    var painReports: [RunPainReport] = []
    var completions: [RunPainReport] = []
    var timeTrials: [RunMark] = []

    /// Short nights are followed by a shorter distance in the same time. `recentShortDistance` reverses the recent
    /// period to make a noisy history.
    static func running(
        calendar: Calendar, end: CalendarDay = quarterEnd, clusters: Int = 6, recentShortDistance: Double = 4_800,
        fasterRecentPairs: Int = 0, kind: RunActivity.Kind = .treadmill, source: DataSourceKind = .appleHealth
    ) -> History {
        var history = History()
        func add(_ offset: Int, short: Bool, distance: Double) {
            let day = end.adding(days: offset, calendar: calendar)
            let morning = day.startDate(in: calendar)
            let run = RunActivity(
                id: "run\(day.month)-\(day.day)", source: source, startedAt: morning.addingTimeInterval(12 * 3_600),
                durationSeconds: 1_800, distanceMeters: distance, elapsedSeconds: 1_800, kind: kind
            )
            var night = DailyMetrics(day: day, sources: [.appleHealth])
            night.sleepSeconds = (short ? 5 : 8) * 3_600
            night.sleepEnd = morning.addingTimeInterval(7 * 3_600)
            history.metrics.append(night)
            history.runs.append(run)
            history.checkIns.append(CheckIn(day: day))
            history.reports.append(RunEffortReport(
                run, sessionRPE: 4, easyRunProtocol: "Treadmill 1%", conditionsComparable: true,
                progressionComparable: true
            ))
        }
        // Two earlier recordings make the route familiar.
        add(-88, short: false, distance: 5_000)
        add(-86, short: true, distance: 4_800)
        for index in 0..<12 {
            add(-82 + 4 * index, short: true, distance: 4_800)
            add(-81 + 4 * index, short: false, distance: 5_000)
        }
        for index in 0..<clusters {
            add(-26 + 4 * index, short: true, distance: index < fasterRecentPairs ? 5_200 : recentShortDistance)
            add(-25 + 4 * index, short: false, distance: 5_000)
        }
        return history
    }
}

private actor Store: MetricsSource, CheckInRepository, ProfileRepository {
    nonisolated let kind = DataSourceKind.appleHealth
    var history: History
    var metricsFail = false
    var checkInsFail = false
    var cardioFail = false
    let cycle: CycleTrackingMode?

    init(_ history: History, cycle: CycleTrackingMode? = nil) {
        self.history = history
        self.cycle = cycle
    }

    func replace(_ history: History) { self.history = history }
    func fail(metrics: Bool = false, checkIns: Bool = false, cardio: Bool = false) {
        cardioFail = cardio
        metricsFail = metrics
        checkInsFail = checkIns
    }

    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] {
        if metricsFail { throw Offline() }
        return history.metrics.filter { range.contains($0.day) }
    }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] { history.runs }
    func cardioActivities(from start: Date, to end: Date) async throws -> [CardioActivity] {
        if cardioFail { throw Offline() }
        return []
    }

    func checkIn(for day: CalendarDay) async throws -> CheckIn? {
        if checkInsFail { throw Offline() }
        return history.checkIns.first { $0.day == day }
    }
    func checkIns(in range: ClosedRange<CalendarDay>) async throws -> [CheckIn] {
        if checkInsFail { throw Offline() }
        return history.checkIns.filter { range.contains($0.day) }
    }
    func save(_ checkIn: CheckIn) async throws {}

    func profile() async throws -> AthleteProfile {
        var profile = AthleteProfile()
        if let cycle { profile.cycleTracking = cycle }
        for report in history.reports { profile.record(report) }
        profile.timeTrialRuns = history.timeTrials
        var goal = TrainingGoal(kind: .hybrid)
        for report in history.painReports { goal.record(report) }
        goal.setRunningSchedule(history.completions.map { answered in
            var completion = PlannedRunCompletion(answered.asActivity)
            completion.severityDuring = answered.severityDuring
            completion.painDuring = answered.painDuring
            return PlannedRun(
                day: CalendarDay(answered.startedAt), purpose: .easy, completion: completion
            )
        })
        profile.goal = goal
        return profile
    }
    func save(_ profile: AthleteProfile) async throws {}
}

private struct Offline: Error {}

private struct UnreadableRecordings: RecordedStrengthSource {
    func strengthActivities(from start: Date, to end: Date) async -> [RecordedStrengthActivity] { [] }
    func readStrengthActivities(from start: Date, to end: Date) async -> RecordedStrengthReading {
        RecordedStrengthReading([], failed: true)
    }
}

private actor Calls {
    private(set) var total = 0

    func record() -> WeatherHour? {
        total += 1
        return nil
    }
}

@MainActor
@Suite("Personal recovery observations")
struct RecoveryObservationsTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }

    private func model(
        _ store: Store, locale: String = "en_US",
        runWeather: @escaping @Sendable (RunActivity) async -> WeatherHour? = { _ in nil },
        cachedRunWeather: @escaping @Sendable (RunActivity) async -> WeatherHour? = { _ in nil }
    ) -> RecoveryProgressModel {
        RecoveryProgressModel(
            sources: [store], checkIns: store, profiles: store, calendar: calendar,
            format: Format(locale: Locale(identifier: locale)), runWeather: runWeather,
            cachedRunWeather: cachedRunWeather
        )
    }

    private func date(_ month: Int, _ day: Int) -> Date {
        CalendarDay(year: 2_026, month: month, day: day).startDate(in: calendar).addingTimeInterval(12 * 3_600)
    }

    private func lines(_ model: RecoveryProgressModel, _ series: String) -> [String] {
        model.observations?.entries.first { $0.id == series }?.lines ?? []
    }

    @Test func anEligibleSeriesAppearsBesideMissingOnesInReadingOrder() async throws {
        let model = model(Store(.running(calendar: calendar)))
        #expect(model.observations == nil)
        await model.load(now: now)
        let card = try #require(model.observations)

        #expect(card.title == "Personal observations")
        #expect(card.entries.map(\.id) == ["lifting", "running", "recovery"])
        #expect(lines(model, "lifting") == ["Not shown: there is no recorded lifting in these dates."])
        #expect(lines(model, "recovery") == [
            "Not shown: confirmed rest days and sleep opportunity are not recorded yet."
        ])
        let running = lines(model, "running")
        #expect(running.count == 3)
        #expect(running.first ==
            "Speed at a similar effort rating after nights under 6 hours, minus after 7 hours or more.")
        #expect(running.dropFirst().first?.hasPrefix("Earlier, ") == true)
        #expect(running.dropFirst().first?.hasSuffix(
            ": 12 matched pairs, median -0.4 km/h, range -0.4 km/h to -0.4 km/h."
        ) == true)
        #expect(running.last?.hasPrefix("Recent, ") == true)
        #expect(running.last?.contains(": 6 matched pairs, median -0.4 km/h") == true)
        #expect(card.limitation.contains("do not show cause"))
        #expect(card.evidence == "Evidence: \(RecoveryObservationsTests.heuristic)")
    }

    private static let heuristic = EvidenceLevel.heuristic.displayName

    @Test func everyLoadDateInAQuarterShowsTheSameComparison() async throws {
        var history = History.running(calendar: calendar)
        // Records of the quarter still being collected point the other way and must not show yet.
        let current = History.running(
            calendar: calendar, end: CalendarDay(year: 2_026, month: 9, day: 30), recentShortDistance: 5_200
        )
        history.metrics += current.metrics
        history.runs += current.runs
        history.checkIns += current.checkIns
        history.reports += current.reports
        let store = Store(history)
        var cards: [RecoveryObservationsCard] = []
        for now in [date(7, 1), date(8, 15), date(9, 30)] {
            let model = model(store)
            await model.load(now: now)
            cards.append(try #require(model.observations))
        }
        #expect(Set(cards).count == 1)
        #expect(cards.first?.period.hasPrefix("Compares Apr 2 to Jun 30, from the last full quarter.") == true)
        #expect(cards.first?.entries[1].lines.count == 3)

        let next = model(store)
        await next.load(now: date(10, 1))
        #expect(lines(next, "running") == [
            "Not shown: no difference was large and consistent enough in both periods to show."
        ])
    }

    @Test func aNewHistoryIsStillBeingCollected() async {
        var history = History.running(calendar: calendar, end: CalendarDay(year: 2_026, month: 9, day: 20))
        let quarterStart = date(7, 1)
        history.runs.removeAll { $0.startedAt < quarterStart }
        let model = model(Store(history))
        await model.load(now: now)
        #expect(lines(model, "running") == ["Not shown: there are no recorded runs in these dates."])
        #expect(model.observations?.period.contains("still being collected for Oct 1.") == true)
    }

    @Test func aPoorNightIsNotAReasonToLeaveARunOut() async {
        var history = History.running(calendar: calendar)
        history.checkIns = history.checkIns.map { CheckIn(day: $0.day, deviationCause: .poorNight) }
        let model = model(Store(history))
        await model.load(now: now)
        #expect(lines(model, "running").count == 3)
    }

    @Test(arguments: [CheckIn.Context.Question.symptoms, .runningPain, .fatigue])
    func aYesToACheckInQuestionLeavesTheRunOut(question: CheckIn.Context.Question) async {
        var history = History.running(calendar: calendar)
        history.checkIns[4] = CheckIn(
            day: history.checkIns[4].day, context: .init(question: question, answer: .yes)
        )
        let model = model(Store(history))
        await model.load(now: now)
        #expect(lines(model, "running").contains { $0.hasPrefix("Runs ruled out by that day's check-in") })
    }

    @Test(arguments: [true, false])
    func aRunWithReportedPainIsLeftOut(planned: Bool) async {
        var history = History.running(calendar: calendar, clusters: 5)
        var report = RunPainReport(history.runs[4])
        report.answer(during: 2, after: 0, settledByMorning: true)
        history.painReports = planned ? [] : [report]
        history.completions = planned ? [report] : []
        let model = model(Store(history))
        await model.load(now: now)
        #expect(lines(model, "running").contains("Runs with reported pain: 1."))
    }

    /// The store keeps only the newest answers, so later ones can push a painful run's answer out.
    @Test func runsOlderThanTheFullPainStoreAreNotCompared() async {
        var history = History.running(calendar: calendar)
        var painful = RunPainReport(history.runs[4])
        painful.answer(during: 6, after: 6, settledByMorning: false)
        let later = (0...RunPainReport.keptCount).map { index in
            var report = RunPainReport(
                activityID: "later\(index)", source: .appleHealth,
                startedAt: date(7, 1).addingTimeInterval(Double(index) * 86_400), durationSeconds: 1_800
            )
            report.answer(during: 0, after: 0, settledByMorning: nil)
            return report
        }
        history.painReports = [painful] + later
        let model = model(Store(history))
        await model.load(now: date(9, 30))
        let shown = lines(model, "running")
        #expect(shown.first == "Not shown: 0 earlier and 0 recent matched pairs. At least 12 and 6 are needed.")
        #expect(shown.contains { $0.hasPrefix("Runs older than the oldest stored pain answer, so pain is unknown:") })
    }

    @Test func aMarkedTimeTrialIsLeftOut() async {
        var history = History.running(calendar: calendar, clusters: 5)
        history.timeTrials = [RunMark(history.runs[4])]
        let model = model(Store(history))
        await model.load(now: now)
        #expect(lines(model, "running").contains("Races, time trials and other kinds of run: 1."))
    }

    @Test func nightsThatCannotBeUsedAreNamedForWhatTheyAre() async {
        var history = History.running(calendar: calendar, clusters: 5)
        history.metrics[4].sleepSeconds = 20 * 3_600
        var other = DailyMetrics(day: history.metrics[6].day, sources: [.garmin])
        other.sleepSeconds = history.metrics[6].sleepSeconds
        other.sleepEnd = history.metrics[6].sleepEnd
        history.metrics[6] = other
        let model = model(Store(history))
        await model.load(now: now)
        let shown = lines(model, "running")
        #expect(shown.contains("Runs after a night with an implausible sleep duration: 1."))
        #expect(shown.contains("Runs after a night recorded by another source, which is not mixed in: 1."))
        #expect(!shown.contains { $0.hasPrefix("Runs after 6 to 7 hours") })
    }

    @Test func otherExclusionsAreNamed() async {
        var history = History.running(calendar: calendar, clusters: 5)
        history.metrics[2].sleepSeconds = 6.5 * 3_600
        history.runs[4].elapsedSeconds = 2_400
        history.metrics[6].sleepEnd = nil
        let model = model(Store(history))
        await model.load(now: now)
        let shown = lines(model, "running")
        #expect(shown.contains("Runs after 6 to 7 hours of sleep, between the two groups: 1."))
        #expect(shown.contains("Runs with pauses, walking or standing: 1."))
        #expect(shown.contains("Runs without a recorded night before them: 1."))
        #expect(shown.contains("First recordings of a route, used only to make it familiar: 2."))
        #expect(shown.contains { $0.hasPrefix("Runs without a comparable partner within 14 days: ") })
    }

    @Test(arguments: [true, false])
    func aFailedReadOfOtherTrainingIsNotTreatedAsNone(cardio: Bool) async {
        let store = Store(.running(calendar: calendar))
        if cardio { await store.fail(cardio: true) }
        let model = RecoveryProgressModel(
            sources: [store], checkIns: store, profiles: store,
            recordedStrength: cardio ? nil : UnreadableRecordings(), calendar: calendar
        )
        await model.load(now: now)
        #expect(lines(model, "running") == ["Not shown: some records could not be read, so nothing was compared."])
    }

    @Test func numbersAndDatesFollowTheLocale() async {
        let model = model(Store(.running(calendar: calendar)), locale: "es_ES")
        await model.load(now: now)
        #expect(lines(model, "running").last?.contains("median -0,4 km/h") == true)
    }

    @Test func aFailedReadHidesTheComparisonAndAReloadRestoresIt() async {
        let store = Store(.running(calendar: calendar))
        let model = model(store)
        await model.load(now: now)
        #expect(lines(model, "running").count == 3)

        let unreadable = ["Not shown: some records could not be read, so nothing was compared."]
        await store.fail(checkIns: true)
        await model.load(now: now)
        #expect(lines(model, "running") == unreadable)
        #expect(lines(model, "lifting") == unreadable)

        await store.fail(metrics: true)
        await model.load(now: now)
        #expect(lines(model, "recovery") == unreadable)

        await store.fail()
        await model.load(now: now)
        #expect(lines(model, "running").count == 3)
    }

    @Test(arguments: [
        (5_200.0, 0),  // The recent period points the other way.
        (4_800.0, 2),  // Same median sign, but 2 of 6 recent pairs disagree.
        (5_000.0, 0)   // No recent difference: a zero median never counts.
    ])
    func aDifferenceThatCouldBeChanceIsNotShown(recentShortDistance: Double, fasterRecentPairs: Int) async {
        let model = model(Store(.running(
            calendar: calendar, recentShortDistance: recentShortDistance,
            fasterRecentPairs: fasterRecentPairs
        )))
        await model.load(now: now)
        #expect(lines(model, "running") == [
            "Not shown: no difference was large and consistent enough in both periods to show."
        ])
    }

    @Test func oneDisagreeingPairInSixStillShows() async {
        let model = model(Store(.running(calendar: calendar, fasterRecentPairs: 1)))
        await model.load(now: now)
        #expect(lines(model, "running").count == 3)
        #expect(model.observations?.limitation.contains("may still be chance") == true)
    }

    @Test func outdoorRunsUseOnlyStoredWeatherAndSayWhenItIsMissing() async {
        let asked = Calls(), cached = Calls()
        let history = History.running(calendar: calendar, kind: .training, source: .garmin)
        let missing = model(
            Store(history), runWeather: { _ in await asked.record() }, cachedRunWeather: { _ in await cached.record() }
        )
        await missing.load(now: now)
        #expect(await asked.total == 0)
        #expect(await cached.total == history.runs.count)
        #expect(lines(missing, "running") == [
            "Not shown: 0 earlier and 0 recent matched pairs. At least 12 and 6 are needed.",
            "Runs without a stored temperature: 38. Outdoor runs need one, and outdoor Apple Health runs never get it."
        ])

        let start = now
        let stored = model(Store(history), cachedRunWeather: { _ in
            WeatherHour(date: start, temperatureCelsius: 12, humidityPercent: 60)
        })
        await stored.load(now: now)
        #expect(lines(stored, "running").count == 3)
    }

    @Test func aCorrectedSessionIsRecomputedOnTheNextLoad() async {
        let store = Store(.running(calendar: calendar))
        let model = model(store)
        await model.load(now: now)
        #expect(lines(model, "running").count == 3)

        await store.replace(.running(calendar: calendar, clusters: 5))
        await model.load(now: now)
        #expect(lines(model, "running") == [
            "Not shown: 12 earlier and 5 recent matched pairs. At least 12 and 6 are needed.",
            "First recordings of a route, used only to make it familiar: 2."
        ])
    }

    @Test func anEmptyHistorySaysSoForEverySeries() async {
        let model = model(Store(History()))
        await model.load(now: now)
        #expect(model.observations?.entries.map(\.lines) == [
            ["Not shown: there is no recorded lifting in these dates."],
            ["Not shown: there are no recorded runs in these dates."],
            ["Not shown: there is no recorded training in these dates."]
        ])
    }

    @Test func runsWithoutAConfirmedProtocolOrWithACycleStayUnmatched() async {
        var unconfirmed = History.running(calendar: calendar)
        unconfirmed.reports = []
        let first = model(Store(unconfirmed))
        await first.load(now: now)
        #expect(lines(first, "running") == [
            "Not shown: no run in these dates has a route name, effort rating and both comparability answers."
        ])

        let cycle = model(Store(.running(calendar: calendar), cycle: .naturalCycle))
        await cycle.load(now: now)
        #expect(lines(cycle, "running") == [
            "Not shown: cycle phase is not confirmed for each run, so runs cannot be matched."
        ])
    }

    @Test func illnessOnTheRunDaysRemovesThosePairs() async {
        var history = History.running(calendar: calendar)
        history.checkIns = history.checkIns.map { CheckIn(day: $0.day, isSick: true) }
        let model = model(Store(history))
        await model.load(now: now)
        #expect(lines(model, "running") == [
            "Not shown: 0 earlier and 0 recent matched pairs. At least 12 and 6 are needed.",
            "Runs ruled out by that day's check-in (illness, pain, warning signs, stress or another cause): 38."
        ])
    }

    @Test func daysWithoutACheckInAreNamed() async {
        var history = History.running(calendar: calendar)
        history.checkIns = []
        let model = model(Store(history))
        await model.load(now: now)
        #expect(lines(model, "running").last == "Runs on days without a check-in: 38.")
    }
}
