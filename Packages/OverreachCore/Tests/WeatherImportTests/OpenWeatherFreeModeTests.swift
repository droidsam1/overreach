import Domain
import Foundation
import Testing
import WeatherImport

struct OpenWeatherFreeModeTests {
    private static let now = Date(timeIntervalSince1970: 1_710_000_000)
    private static let area = WeatherArea(latitude: 42.6, longitude: -8.4)

    private static let freeBody = Data("""
    {"list":[
    {"dt":1710000000,"main":{"temp":8.5,"humidity":70},"wind":{"speed":3},"pop":0.4,
     "weather":[{"id":500}],"sys":{"pod":"d"}},
    {"dt":1710010800,"main":{"temp":6},"pop":0,"weather":[{"id":800}],"sys":{"pod":"n"}}]}
    """.utf8)
    private static let oneCallBody = Data(#"{"data":[{"dt":1710000000,"temp":8}]}"#.utf8)
    private static let airBody = Data(#"""
    {"list":[{"dt":1710000000,"main":{"aqi":3}},{"dt":1710003600,"main":{"aqi":4}},
    {"dt":1710010800,"main":{"aqi":8}}]}
    """#.utf8)

    @Test func freeForecastStepsLastThreeHours() throws {
        let hours = try OpenWeatherFreeForecast.decode(Self.freeBody)
        #expect(hours.count == 2)
        #expect(hours[0].temperatureCelsius == 8.5 && hours[0].humidityPercent == 70)
        #expect(hours[0].windMetersPerSecond == 3 && hours[0].precipitationProbability == 0.4)
        #expect(hours[0].conditionCode == 500 && hours[0].isDaylight == true && hours[1].isDaylight == false)
        #expect(hours[0].duration == 10_800 && hours[1].duration == 10_800)
        #expect(WeatherHour(date: Self.now).duration == 3_600)
    }

    @Test func freeRequestUsesTheFreeEndpointWithTheCoarseArea() throws {
        let area = try #require(Self.area)
        let url = try #require(OpenWeatherFreeForecast.url(for: area, key: "k"))
        #expect(url.path == "/data/2.5/forecast")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        #expect(items?.first { $0.name == "lat" }?.value == "42.6")
        #expect(items?.first { $0.name == "units" }?.value == "metric")
    }

    @Test func aKeyWithoutOneCallFallsBackToTheFreeForecast() async {
        let calls = Calls()
        let weather = service(calls: calls) { url in
            url.path.contains("onecall") ? .rejected : .data(Self.freeBody)
        }
        #expect(await weather.validate(key: "free") == .validFree)
        #expect(calls.paths == ["/data/4.0/onecall/timeline/1h", "/data/2.5/forecast"])
    }

    @Test func fallbackAlsoCoversForbiddenAndStillRejectsBadKeys() async {
        let forbidden = service(calls: Calls()) { url in
            url.path.contains("onecall") ? .backOff : .data(Self.freeBody)
        }
        #expect(await forbidden.validate(key: "free") == .validFree)
        let bad = service(calls: Calls()) { _ in .rejected }
        #expect(await bad.validate(key: "bad") == .rejected)
        let full = service(calls: Calls()) { _ in .data(Self.oneCallBody) }
        #expect(await full.validate(key: "paid") == .valid)
        let offline = service(calls: Calls()) { _ in .unavailable }
        #expect(await offline.validate(key: "x") == .unavailable)
    }

    @Test func freeModeFetchesTheFreeForecastAndHasNoHistory() async throws {
        let calls = Calls()
        let weather = service(calls: calls) { _ in .data(Self.freeBody) }
        await weather.setMode(.free)
        #expect(await weather.provider() == .openWeatherFree)
        let area = try #require(Self.area)
        let forecast = await weather.forecast(for: area, forceRefresh: false)
        #expect(forecast.hours.count == 2 && forecast.hours[0].duration == 10_800)
        #expect(calls.paths == ["/data/2.5/forecast", "/data/2.5/air_pollution/forecast"])
        #expect(forecast.hours[0].airQualityIndex == nil) // The weather fixture is not an air-quality response.

        let past = await weather.historical(for: area, at: Self.now.addingTimeInterval(-7_200))
        #expect(past == nil)
        #expect(calls.paths.count == 2)
    }

    @Test func airPollutionUsesCoarseAreaAndRejectsOutOfRangeAQI() throws {
        let area = try #require(Self.area)
        let url = try #require(OpenWeatherAirPollution.forecastURL(for: area, key: "k"))
        #expect(url.path == "/data/2.5/air_pollution/forecast")
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        #expect(items?.first { $0.name == "lat" }?.value == "42.6")
        #expect(items?.first { $0.name == "appid" }?.value == "k")
        let air = try OpenWeatherAirPollution.decode(Self.airBody)
        #expect(air.count == 2 && air.map(\.airQualityIndex) == [3, 4])
    }

    @Test func airPollutionHistoryUsesTheActivityHourAndCoarseArea() throws {
        let area = try #require(Self.area)
        let url = try #require(
            OpenWeatherAirPollution.historyURL(for: area, at: Date(timeIntervalSince1970: 1_700_003_020), key: "k")
        )
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        #expect(url.path == "/data/2.5/air_pollution/history")
        #expect(items?.first { $0.name == "start" }?.value == "1700002800")
        #expect(items?.first { $0.name == "end" }?.value == "1700006400")
        #expect(items?.first { $0.name == "lat" }?.value == "42.6")
    }

    @Test func airQualityMergesTheWorstValueAcrossCoarseForecastPeriods() throws {
        let air = try OpenWeatherAirPollution.decode(Self.airBody)
        let weather = [
            WeatherHour(date: Self.now, temperatureCelsius: 20, durationSeconds: 10_800),
            WeatherHour(date: Self.now.addingTimeInterval(30_000), temperatureCelsius: 21, durationSeconds: 10_800),
        ]
        let merged = OpenWeatherAirPollution.merging(air, into: weather)
        #expect(merged[0].airQualityIndex == 4)
        #expect(merged[1].airQualityIndex == nil)
        #expect(merged[0].temperatureCelsius == 20)
    }

    @Test func freeForecastMergesAQIWithoutBlockingWeatherWhenAirEndpointFails() async throws {
        let calls = Calls()
        let weatherBody = Data(#"{"list":[{"dt":1710000000,"main":{"temp":9},"weather":[{"id":800}]}]}"#.utf8)
        let air = Data(#"{"list":[{"dt":1710000000,"main":{"aqi":4}}]}"#.utf8)
        let client = service(calls: calls) { url in
            url.path.contains("air_pollution") ? .data(air) : .data(weatherBody)
        }
        await client.setMode(.free)
        let area = try #require(Self.area)
        let forecast = await client.forecast(for: area)
        #expect(forecast.first?.temperatureCelsius == 9)
        #expect(forecast.first?.airQualityIndex == 4)

        let unavailable = service(calls: Calls()) { url in
            url.path.contains("air_pollution") ? .unavailable : .data(weatherBody)
        }
        await unavailable.setMode(.free)
        #expect(await unavailable.forecast(for: area).first?.airQualityIndex == nil)
        #expect(await unavailable.forecast(for: area).first?.temperatureCelsius == 9)
    }

    @Test func changingModeDropsStoredForecastsAndDisconnectingResetsIt() async throws {
        let weather = service(calls: Calls()) { url in
            url.path.contains("onecall") ? .data(Self.oneCallBody) : .data(Self.freeBody)
        }
        let area = try #require(Self.area)
        _ = await weather.forecast(for: area)
        #expect(await weather.cachedForecast(for: area) != nil)
        await weather.setMode(.free)
        #expect(await weather.cachedForecast(for: area) == nil)
        try await weather.disconnect()
        #expect(await weather.mode() == .oneCall)
    }

    private func service(
        calls: Calls, respond: @escaping @Sendable (URL) -> OpenWeatherService.Response
    ) -> OpenWeatherService {
        let cache = FileManager.default.temporaryDirectory.appending(path: "overreach-free-" + UUID().uuidString)
            .appending(path: "cache.json")
        return OpenWeatherService(
            cacheFile: cache, readKey: { "key" }, writeKey: { _ in },
            request: { calls.record($0); return respond($0) }, now: { Self.now }
        )
    }
}

private final class Calls: @unchecked Sendable {
    private let lock = NSLock()
    private var urls: [URL] = []
    var paths: [String] { lock.withLock { urls.map(\.path) } }
    func record(_ url: URL) { lock.withLock { urls.append(url) } }
}
