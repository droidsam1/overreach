import Analytics
import Domain
import Foundation
import TrainingServices

extension RecoveryProgressModel {
    /// The sections of the screen. Today opens `.recovery` directly and Plan opens `.progress`.
    public enum Section: String, Hashable, Sendable, CaseIterable {
        case recovery, recentLoad, progress
    }

    /// What the charts are drawn from, kept so changing the interval does not read the sources again.
    struct TrendInputs {
        let today: CalendarDay
        let metrics: [DailyMetrics]
        let rawMetrics: [DailyMetrics]
        let hrvSeries: HRVSeriesID?
        let record: TrainingRecord
    }

    /// The first day to read: the longest chart, or the quarter the personal observations compare if earlier.
    nonisolated static func earliestDay(now: Date, calendar: Calendar) -> CalendarDay {
        let today = CalendarDay(now, calendar: calendar)
        let charts = today.adding(days: 1 - (TrendRange.allCases.map(\.days).max() ?? 90), calendar: calendar)
        return min(charts, RetrospectiveObservations.Window(now: now, calendar: calendar).first)
    }

    nonisolated static func loadTracks(
        _ runs: [RunActivity], from source: @Sendable (RunActivity) async -> RunningTrack?
    ) async -> [String: RunningTrack] {
        var tracks: [String: RunningTrack] = [:]
        for run in runs {
            guard !Task.isCancelled else { break }
            if let track = await source(run) { tracks[run.id] = track }
        }
        return tracks
    }

    nonisolated static func assessmentKey(for run: RunActivity) -> String {
        "\(run.source.rawValue):\(run.id)"
    }

    nonisolated static func loadRunningBlocks(
        _ runs: [RunActivity], from source: @Sendable (RunActivity) async -> RunningTrack?, maxHeartRate: Double?
    ) async -> [RunningBlockComparison.Result] {
        var results: [RunningBlockComparison.Result] = []
        for run in runs {
            guard !Task.isCancelled else { break }
            if let track = await source(run) {
                results += RunningBlockComparison.observations(for: run, track: track, maxHeartRate: maxHeartRate)
            }
        }
        return results
    }

    nonisolated static func addEnvironmentalAssessments(
        _ blocks: [RunningBlockComparison.Result],
        runWeather: @Sendable (RunActivity) async -> WeatherHour?,
        read: @Sendable () -> [String: RunEnvironmentalAssessment],
        save: @Sendable ([String: RunEnvironmentalAssessment]) -> Void
    ) async -> [RunningBlockComparison.Result] {
        var assessments = read().filter { $0.value.version == RunEnvironmentalAssessment.currentVersion }
        let runs = Array(Set(blocks.map(\.run)).sorted { $0.startedAt > $1.startedAt }.prefix(40))
        var didAssess = false
        for run in runs where assessments[assessmentKey(for: run)] == nil {
            guard !Task.isCancelled, let weather = await runWeather(run) else { continue }
            assessments[assessmentKey(for: run)] = RunEnvironmentalAssessment(weather: weather)
            didAssess = true
        }
        if didAssess { save(assessments) }
        return blocks.map { result in
            result.withEnvironmentalAssessment(assessments[assessmentKey(for: result.run)])
        }
    }
}
