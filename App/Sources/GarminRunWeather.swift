import Domain
import Foundation

/// Crosses the Garmin and weather source boundary with only the run's start hour and a coarse area.
struct GarminRunWeather: Sendable {
    let weather: any WeatherSource
    let tracks: any RunningTrackSource

    func weather(for run: RunActivity) async -> WeatherHour? {
        guard await weather.isConfigured(), let area = await area(for: run) else { return nil }
        return await weather.historical(for: area, at: run.startedAt)
    }

    /// Stored weather only: nothing is sent to the provider.
    func cachedWeather(for run: RunActivity) async -> WeatherHour? {
        guard let area = await area(for: run) else { return nil }
        return await weather.cachedHistorical(for: area, at: run.startedAt)
    }

    private func area(for run: RunActivity) async -> WeatherArea? {
        guard run.source == .garmin, run.kind == .training || run.kind == .race,
              let track = await tracks.runningTrack(for: run) else { return nil }
        return track.samples.lazy.compactMap { sample -> WeatherArea? in
            guard let latitude = sample.latitude, let longitude = sample.longitude else { return nil }
            return WeatherArea(latitude: latitude, longitude: longitude)
        }.first
    }
}
