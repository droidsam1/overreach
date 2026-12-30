import Domain
import Foundation

/// What the app remembers about the provider choice.
public struct WeatherProviderChoice: Codable, Equatable, Sendable {
    public enum Family: String, Codable, Sendable {
        case openMeteo
        case openWeather
    }

    public var family: Family?
    public var openMeteoConfirmed = false

    public init(family: Family? = nil, openMeteoConfirmed: Bool = false) {
        self.family = family
        self.openMeteoConfirmed = openMeteoConfirmed
    }
}

/// Routes the shipping distribution through OpenWeather. Existing Open-Meteo selections migrate to the OpenWeather
/// flow because Open-Meteo's hosted Free API is non-commercial.
public actor WeatherProviders: WeatherSource, WeatherProviderSelection {
    private let openWeather: OpenWeatherService
    private let read: @Sendable () -> WeatherProviderChoice
    private let write: @Sendable (WeatherProviderChoice) -> Void

    public init(
        openMeteo _: OpenMeteoService, openWeather: OpenWeatherService,
        read: @escaping @Sendable () -> WeatherProviderChoice,
        write: @escaping @Sendable (WeatherProviderChoice) -> Void
    ) {
        self.openWeather = openWeather
        self.read = read
        self.write = write
        // Existing users previously confirmed the hosted Free API; this distribution transitions to their own key.
        if read().family == .openMeteo {
            var choice = read()
            choice.family = .openWeather
            write(choice)
        }
    }

    public func selectedProvider() async -> WeatherProvider {
        guard await openWeather.isConfigured() else { return .openWeatherFree }
        return await openWeather.provider()
    }

    public func select(_ provider: WeatherProvider) async {
        guard provider.isOpenWeather else { return }
        let previousProvider = await openWeather.provider()
        let previousMode = await openWeather.mode()
        var choice = read()
        choice.family = .openWeather
        write(choice)
        let requestedMode: OpenWeatherMode = provider == .openWeatherFree ? .free : .oneCall
        await openWeather.setMode(requestedMode)
        if previousMode != requestedMode || previousProvider != provider {
            await openWeather.discardAllForecasts()
        }
    }

    public func isReady(_ provider: WeatherProvider) async -> Bool {
        guard provider.isOpenWeather else { return false }
        return await openWeather.isConfigured()
    }

    public func confirmOpenMeteo() async {
        // Kept to decode old clients; the shipping app no longer requests consent for this provider.
    }

    public func reportMissingArea() async -> UUID? { await openWeather.reportMissingArea() }

    public func isConfigured() async -> Bool { await openWeather.isConfigured() }
    public func provider() async -> WeatherProvider { await openWeather.provider() }

    public func historical(for area: WeatherArea, at date: Date) async -> WeatherHour? {
        await openWeather.historical(for: area, at: date)
    }

    public func cachedHistorical(for area: WeatherArea, at date: Date) async -> WeatherHour? {
        await openWeather.cachedHistorical(for: area, at: date)
    }

    public func forecast(for area: WeatherArea) async -> [WeatherHour] {
        await openWeather.forecast(for: area)
    }

    public func cachedForecast(for area: WeatherArea) async -> WeatherForecast? {
        await openWeather.cachedForecast(for: area)
    }

    public func forecast(for area: WeatherArea, forceRefresh: Bool) async -> WeatherForecast {
        await openWeather.forecast(for: area, forceRefresh: forceRefresh)
    }

    public func discardForecast(for area: WeatherArea) async { await openWeather.discardForecast(for: area) }
    public func discardAllForecasts() async { await openWeather.discardAllForecasts() }
}
