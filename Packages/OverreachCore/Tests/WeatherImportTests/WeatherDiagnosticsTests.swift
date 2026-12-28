import Domain
import Foundation
import Testing
import WeatherImport

private actor WeatherJournal: DiagnosticJournal {
    private var entries: [DiagnosticEvent] = []
    func record(_ event: DiagnosticEvent) { entries.append(event) }
    func events() -> [DiagnosticEvent] { entries }
    func clear() { entries.removeAll() }
}

private actor WeatherResponses {
    var values: [OpenWeatherService.Response]
    init(_ values: [OpenWeatherService.Response]) { self.values = values }
    func next() -> OpenWeatherService.Response {
        values.isEmpty ? .unavailable : values.removeFirst()
    }
}

struct WeatherDiagnosticsTests {
    private func area() throws -> WeatherArea { try #require(WeatherArea(latitude: 40, longitude: -3)) }
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func service(
        meteo: Bool, responses: WeatherResponses, journal: WeatherJournal
    ) -> any WeatherSource {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let date = now
        if meteo {
            return OpenMeteoService(cacheFile: file, request: { _ in await responses.next() },
                                    now: { date }, diagnostics: journal)
        }
        return OpenWeatherService(cacheFile: file, readKey: { "fixture-secret" }, writeKey: { _ in },
                                  request: { _ in await responses.next() }, now: { date }, diagnostics: journal)
    }

    private func body(meteo: Bool, timestamp: Double) -> Data {
        let json = meteo
            ? "{\"hourly\":{\"time\":[\(timestamp)],\"temperature_2m\":[12]}}"
            : "{\"data\":[{\"dt\":\(timestamp),\"temp\":12}]}"
        return Data(json.utf8)
    }

    @Test(arguments: [true, false])
    func tomorrowIsAnEmptyDayWithUsableFutureHours(meteo: Bool) async throws {
        let tomorrow = try #require(Calendar.current.dateInterval(of: .day, for: now)?.end)
        let responses = WeatherResponses([.data(body(meteo: meteo, timestamp: tomorrow.timeIntervalSince1970 + 3_600))])
        let journal = WeatherJournal()
        let forecast = await service(meteo: meteo, responses: responses, journal: journal).forecast(
            for: try area(), forceRefresh: false
        )
        let event = try #require(await journal.events().last)
        #expect(forecast.hours.count == 1)
        #expect(forecast.outcome == .empty)
        #expect(event.outcome == .empty)
        #expect(event.attemptID == forecast.attemptID)
    }

    @Test(arguments: [true, false])
    func failuresKeepTheCacheAndCorrelateTheNotice(meteo: Bool) async throws {
        let responses = WeatherResponses([
            .data(body(meteo: meteo, timestamp: now.timeIntervalSince1970)),
            .rejected
        ])
        let journal = WeatherJournal()
        let source = service(meteo: meteo, responses: responses, journal: journal)
        let first = await source.forecast(for: try area(), forceRefresh: false)
        let fallback = await source.forecast(for: try area(), forceRefresh: true)
        let event = try #require(await journal.events().last)
        #expect(fallback.hours == first.hours)
        #expect(fallback.outcome == .usedFallback(reason: .unauthorized))
        #expect(event.outcome == fallback.outcome)
        #expect(event.attemptID == fallback.attemptID)
        #expect(event.attemptID != first.attemptID)
    }

    @Test(arguments: [true, false])
    func failureKindsAreDistinct(meteo: Bool) async throws {
        let cases: [(OpenWeatherService.Response, DiagnosticFailure)] = [
            (.rejected, .unauthorized), (.forbidden, .permissionDenied),
            (.backOff, .rateLimited), (.unavailable, .transport), (.data(Data("invalid".utf8)), .decoding)
        ]
        for (response, reason) in cases {
            let journal = WeatherJournal()
            let source = service(meteo: meteo, responses: WeatherResponses([response]), journal: journal)
            let result = await source.forecast(for: try area(), forceRefresh: false)
            #expect(result.outcome == .failed(reason: reason))
            #expect(await journal.events().last?.outcome == result.outcome)
        }
    }

    private enum SaveFailure: Error { case keychain }

    @Test func keychainFailureHasItsOwnLinkedAttempt() async throws {
        let journal = WeatherJournal()
        let date = now
        let source = OpenWeatherService(
            cacheFile: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),
            readKey: { nil }, writeKey: { _ in throw SaveFailure.keychain },
            request: { _ in .unavailable }, now: { date }, diagnostics: journal
        )
        let result = await source.configureWithDiagnostics(key: "fixture-secret")
        let event = try #require(await journal.events().last)
        #expect(!result.saved)
        #expect(event.attemptID == result.attemptID)
        #expect(event.operation == .weatherSetup)
        #expect(event.outcome == .failed(reason: .persistence))
    }

    @Test func setupRecordsMissingAreaAndRejectedKey() async throws {
        let journal = WeatherJournal()
        let responses = WeatherResponses([.forbidden, .rejected])
        let date = now
        let source = OpenWeatherService(
            cacheFile: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString),
            readKey: { nil }, writeKey: { _ in }, request: { _ in await responses.next() },
            now: { date }, diagnostics: journal
        )
        let missing = await source.reportMissingArea()
        #expect(await source.validate(key: "fixture-secret") == .rejected)
        let events = await journal.events()
        #expect(events.first?.attemptID == missing)
        #expect(events.first?.outcome == .failed(reason: .notConfigured))
        #expect(events.last?.operation == .weatherSetup)
        #expect(events.last?.outcome == .failed(reason: .unauthorized))
        let encoded = String(data: try JSONEncoder().encode(events), encoding: .utf8)
        #expect(encoded?.contains("fixture-secret") == false)
    }
}
