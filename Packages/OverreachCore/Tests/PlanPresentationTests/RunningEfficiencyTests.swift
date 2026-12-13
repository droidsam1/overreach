import Analytics
import Domain
import Fixtures
import Foundation
import PlanPresentation
import PresentationKit
import Testing

private struct EfficiencyRunSource: MetricsSource {
    let activities: [RunActivity]
    var kind: DataSourceKind { .garmin }
    func isAvailable() async -> Bool { true }
    func dailyMetrics(in range: ClosedRange<CalendarDay>) async throws -> [DailyMetrics] { [] }
    func runs(from start: Date, to end: Date) async throws -> [RunActivity] {
        activities.filter { (start...end).contains($0.startedAt) }
    }
}

private actor EfficiencyWeather {
    private(set) var requests = 0
    func temperature(for run: RunActivity) -> Double? {
        requests += 1
        return run.id == "0" ? 10 : 25
    }
}

private actor EfficiencyWeatherGate {
    private var requested = false
    private var response: CheckedContinuation<Double?, Never>?
    private var started: CheckedContinuation<Void, Never>?
    func temperature() async -> Double? {
        if requested { return nil }
        requested = true
        return await withCheckedContinuation { continuation in
            response = continuation
            started?.resume()
            started = nil
        }
    }
    func waitUntilStarted() async {
        if response != nil { return }
        await withCheckedContinuation { started = $0 }
    }
    func finish() {
        response?.resume(returning: nil)
        response = nil
    }
}

@MainActor
@Suite("Easy-run heart-rate trend in Plan")
struct RunningEfficiencyTests {
    private let now = Date(timeIntervalSince1970: 1_790_000_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        return calendar
    }

    private var runs: [RunActivity] {
        [35, 25, 15, 5].enumerated().map { index, daysAgo in
            RunActivity(id: String(index), source: .garmin,
                        startedAt: now.addingTimeInterval(-Double(daysAgo) * 86_400),
                        durationSeconds: 1_850 - Double(index) * 55, distanceMeters: 5_000,
                        averageHeartRate: 140, elevationGainMeters: 20, elevationLossMeters: 20)
        }
    }

    private func profile(runs: [RunActivity]) -> AthleteProfile {
        var goal = TrainingGoal(kind: .hybrid, running: RunningGoal(distanceMeters: 5_000, targetSeconds: 1_500))
        goal.setRunningSchedule(runs.map {
            PlannedRun(day: CalendarDay($0.startedAt, calendar: calendar), purpose: .easy,
                       completion: PlannedRunCompletion($0))
        })
        return AthleteProfile(goal: goal)
    }

    private func model(
        runs: [RunActivity], profile: AthleteProfile? = nil,
        temperature: @escaping @Sendable (RunActivity) async -> Double? = { _ in nil }
    ) async throws -> (PlanModel, TestStore) {
        let store = TestStore()
        try await store.save(profile ?? self.profile(runs: runs))
        let fixedNow = now
        let model = PlanModel(profiles: store, workouts: store, exercises: store, progression: store,
                              clock: { fixedNow }, calendar: calendar,
                              runSources: [EfficiencyRunSource(activities: runs)], runTemperature: temperature)
        await model.load()
        return (model, store)
    }

    @Test func showsDirectionEvidenceCaveatAndDisclaimerWithoutChangingPacesOrPlan() async throws {
        let race = RunActivity(id: "race", source: .garmin, startedAt: runs[0].startedAt,
                               durationSeconds: 1_500, distanceMeters: 5_000, kind: .race)
        let (model, store) = try await model(runs: runs + [race], profile: profile(runs: runs))
        let intensity = try #require(model.runningIntensity)
        let profile = await store.profile()
        #expect(model.runningEfficiencyLine == nil)
        await model.loadRunningEfficiency()
        let line = try #require(model.runningEfficiencyLine)
        #expect(line.text.hasPrefix("Recent easy runs were faster"))
        #expect(line.text.hasSuffix("Heat, hills and fatigue can affect pace and heart rate."))
        #expect(line.evidence == "limited evidence")
        #expect(model.runningEfficiencyDisclaimer == HealthAdviceText.disclaimer)
        #expect(model.runningIntensity == intensity)
        #expect(await store.profile() == profile)
    }

    @Test func shortHistoryHidesTheCardAndDoesNotFetchWeather() async throws {
        let weather = EfficiencyWeather()
        let (model, _) = try await model(
            runs: Array(runs.dropLast()), temperature: { await weather.temperature(for: $0) }
        )
        await model.loadRunningEfficiency()
        #expect(model.runningEfficiencyLine == nil)
        #expect(model.runningEfficiencyDisclaimer == nil)
        #expect(await weather.requests == 0)
    }

    @Test func knownHeatDifferenceHidesTheTrendAndCachesTheUnavailableResult() async throws {
        let weather = EfficiencyWeather()
        let (model, _) = try await model(runs: runs, temperature: { await weather.temperature(for: $0) })
        await model.loadRunningEfficiency()
        #expect(model.runningEfficiencyLine == nil)
        #expect(await weather.requests == 4)
        await model.loadRunningEfficiency()
        #expect(await weather.requests == 4)
    }

    @Test func differentCoarseHeatAndAirQualityBandsDoNotFormAComparisonCohort() {
        let temperatures = Dictionary(uniqueKeysWithValues: runs.map { ($0, 20.0) })
        let assessments = Dictionary(uniqueKeysWithValues: runs.enumerated().map { index, run in
            let heat = index < 2 ? 10.0 : 36.0
            let aqi = index < 2 ? 1 : 5
            return (run, RunEnvironmentalAssessment(
                weather: WeatherHour(
                    date: run.startedAt, temperatureCelsius: heat, humidityPercent: 70, airQualityIndex: aqi
                )
            ))
        })
        #expect(RunningEfficiencyTrend.direction(
            for: runs, temperatures: temperatures, environmentalAssessments: assessments, calendar: calendar
        ) == nil)
    }

    @Test func unlinkingARunImmediatelyHidesTheCachedTrend() async throws {
        let (model, store) = try await model(runs: runs)
        await model.loadRunningEfficiency()
        #expect(model.runningEfficiencyLine != nil)
        try await store.save(profile(runs: Array(runs.dropLast())))
        await model.load()
        #expect(model.runningEfficiencyLine == nil)
        await model.loadRunningEfficiency()
        #expect(model.runningEfficiencyLine == nil)
        try await store.save(profile(runs: runs))
        await model.load()
        await model.loadRunningEfficiency()
        #expect(model.runningEfficiencyLine != nil)
    }

    @Test func unlinkedRunsAndMarkedTrialsDoNotCountAsEasyRuns() async throws {
        let (unlinked, _) = try await model(runs: runs, profile: profile(runs: []))
        await unlinked.loadRunningEfficiency()
        #expect(unlinked.runningEfficiencyRuns.isEmpty)
        #expect(unlinked.runningEfficiencyLine == nil)
        var marked = profile(runs: runs)
        marked.timeTrialRuns = [RunMark(runs[0])]
        let (trial, _) = try await model(runs: runs, profile: marked)
        await trial.loadRunningEfficiency()
        #expect(trial.runningEfficiencyRuns.count == 3)
        #expect(trial.runningEfficiencyLine == nil)
    }

    @Test func removingTheRunningGoalWhileWeatherLoadsDiscardsTheResult() async throws {
        let gate = EfficiencyWeatherGate()
        let (model, store) = try await model(runs: runs, temperature: { _ in await gate.temperature() })
        let loading = Task { await model.loadRunningEfficiency() }
        await gate.waitUntilStarted()
        try await store.save(AthleteProfile())
        await model.load()
        await gate.finish()
        await loading.value
        #expect(model.runningEfficiencyLine == nil)
        #expect(model.runningEfficiencyRuns.isEmpty)
    }

    @Test func cancelledWeatherLoadCanBeRetried() async throws {
        let gate = EfficiencyWeatherGate()
        let (model, _) = try await model(runs: runs, temperature: { _ in
            if Task.isCancelled { return nil }
            return await gate.temperature()
        })
        let loading = Task { await model.loadRunningEfficiency() }
        await gate.waitUntilStarted()
        loading.cancel()
        await gate.finish()
        await loading.value
        #expect(model.runningEfficiencyLine == nil)
        await model.loadRunningEfficiency()
        #expect(model.runningEfficiencyLine != nil)
    }
}
