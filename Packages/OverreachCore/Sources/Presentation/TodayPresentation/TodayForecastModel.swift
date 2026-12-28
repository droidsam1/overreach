import Analytics
import Domain
import Foundation
import Observation
import PresentationKit

public struct RunWindowPreference: Codable, Equatable, Sendable {
    public let startMinute: Int
    /// 1,440 means midnight at the end of the day.
    public let endMinute: Int
    public let durationMinutes: Int

    public init(startMinute: Int, endMinute: Int, durationMinutes: Int) {
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.durationMinutes = durationMinutes
    }

    public var isValid: Bool {
        (0..<1_440).contains(startMinute) && (1...1_440).contains(endMinute)
            && endMinute > startMinute && (15...240).contains(durationMinutes)
    }
}

@MainActor
@Observable
public final class TodayForecastModel {
    /// What the Today toolbar weather button shows.
    public enum ToolbarState: Equatable, Sendable {
        /// The selected provider is not set up (no key, or Open-Meteo not confirmed).
        case notConnected
        /// A key but no saved area.
        case needsArea
        /// A key and an area, and no forecast yet.
        case loading
        /// A forecast for the rest of today.
        case ready
        /// The available forecast starts tomorrow or later.
        case noRemainingForecast
        /// A key and an area, but the forecast could not be loaded.
        case unavailable
    }

    /// The kind of weather, for colouring the symbol. The view maps it to design-system colours.
    public enum Sky: Equatable, Sendable {
        case clear
        case clearNight
        case partlyCloudy
        case partlyCloudyNight
        case cloudy
        case rain
        case thunderstorm
        case snow
        case fog
    }

    public struct Hour: Identifiable, Sendable {
        public let id: Date
        public let temperature: String?
        public let conditions: String?
        public let precipitation: String?
        public let airQuality: String?
        public let symbol: String
        public let sky: Sky?
        public let heatNote: String?
    }

    public struct Window: Identifiable, Sendable {
        public let start: Date
        public let end: Date
        public var id: Date { start }
    }

    public struct RunSuggestion: Identifiable, Sendable {
        public let start: Date
        public let end: Date
        public let recommendation: String
        public let mainFactor: String
        public var id: Date { start }
    }

    private struct Periods {
        let dry: [Window]
        let sunny: [Window]
    }

    public private(set) var isConfigured = false
    public private(set) var area: WeatherArea?
    public private(set) var hours: [Hour] = []
    public private(set) var dryWindows: [Window] = []
    public private(set) var sunnyWindows: [Window] = []
    public private(set) var isLoading = false
    /// When the shown forecast was fetched. It can be hours old while a refresh runs or the network is down.
    public private(set) var updatedAt: Date?
    public private(set) var isLocating = false
    public private(set) var locationUnavailable = false

    private let source: any WeatherSource
    private let locate: @MainActor () async -> WeatherArea?
    private let storeArea: @MainActor (WeatherArea?) -> Void
    private let runWindowPreference: RunWindowPreference?
    private let storeRunWindowPreference: @MainActor (RunWindowPreference) -> Void
    private let calendar: Calendar
    private let format: Format
    private var loadID = UUID()
    private var hasLoaded = false
    private var hasForecastAfterToday = false
    private var forecastHours: [WeatherHour] = []

    public init(
        source: any WeatherSource, area: WeatherArea? = nil, calendar: Calendar = .current,
        format: Format = Format(), locate: @escaping @MainActor () async -> WeatherArea?,
        storeArea: @escaping @MainActor (WeatherArea?) -> Void,
        runWindowPreference: RunWindowPreference? = nil,
        storeRunWindowPreference: @escaping @MainActor (RunWindowPreference) -> Void = { _ in }
    ) {
        self.source = source
        self.area = area
        self.calendar = calendar
        self.format = format
        self.locate = locate
        self.storeArea = storeArea
        self.runWindowPreference = runWindowPreference?.isValid == true ? runWindowPreference : nil
        self.storeRunWindowPreference = storeRunWindowPreference
    }

    /// The provider behind the forecast on screen, for the attribution link and its limits.
    public private(set) var provider: WeatherProvider = .openMeteo
    public var attributionTitle: String { provider.attributionTitle }
    public var attributionURL: URL? { provider.attributionURL }
    /// Shown under the forecast when the provider only gives 3-hour steps.
    public var resolutionNote: String? {
        provider == .openWeatherFree ? L10n.text("This forecast has 3-hour steps.") : nil
    }

    /// "Updated 14:05" for the forecast on screen, nil when its age is unknown.
    public var updatedText: String? {
        guard let updatedAt, !hours.isEmpty else { return nil }
        let style = Date.FormatStyle(
            date: .omitted, time: .shortened, locale: format.locale, calendar: calendar, timeZone: calendar.timeZone
        )
        return L10n.format("Updated {1}", updatedAt.formatted(style))
    }

    /// The current forecast interval only; later heat must not be presented as current conditions.
    public private(set) var currentRunHeatNote: String?
    /// Full-session forecast windows for the athlete's selected availability and planned duration.
    public private(set) var recommendedRunWindows: [RunSuggestion] = []
    public private(set) var runAvailabilityStart: Date?
    public private(set) var runAvailabilityEnd: Date?
    public private(set) var plannedRunDurationMinutes = 60
    public private(set) var forecastIsStale = false
    public private(set) var diagnosticAttemptID: UUID?
    public private(set) var forecastOutcome: DiagnosticOutcome?

    public var toolbarSymbol: String { hours.first?.symbol ?? "cloud.sun" }
    public var toolbarTemperature: String? { hours.first?.temperature }
    /// The sky of the first forecast hour, only when the toolbar shows a forecast.
    public var toolbarSky: Sky? { toolbarState == .ready ? hours.first?.sky : nil }

    public var toolbarState: ToolbarState {
        guard hasLoaded else { return .loading }
        guard isConfigured else { return .notConnected }
        guard area != nil else { return .needsArea }
        if !hours.isEmpty { return .ready }
        if isLoading { return .loading }
        return hasForecastAfterToday ? .noRemainingForecast : .unavailable
    }

    public var warningText: String? {
        guard let forecastOutcome else { return nil }
        switch forecastOutcome {
        case .failed(let reason), .usedFallback(let reason):
            switch reason {
            case .notConfigured: return L10n.text("Set up a weather provider and area to get a forecast.")
            case .unauthorized, .permissionDenied:
                return L10n.text("OpenWeather rejected the key. Check your weather settings.")
            case .rateLimited: return L10n.text("Weather request limit reached. Try again later.")
            case .decoding: return L10n.text("The weather response could not be read. Try again later.")
            case .transport: return L10n.text("Could not reach the weather provider. Check your connection.")
            default: return L10n.text("The forecast is unavailable. Try refreshing later.")
            }
        case .empty: return L10n.text("No forecast hours remain for today.")
        default: return nil
        }
    }

    public var toolbarAccessibilityLabel: String {
        toolbarState == .notConnected ? L10n.text("Weather not connected") : L10n.text("Weather today")
    }

    public var toolbarAccessibilityValue: String {
        switch toolbarState {
        case .notConnected: ""
        case .needsArea: L10n.text("Weather area not set")
        case .loading: L10n.text("Loading weather")
        case .noRemainingForecast: L10n.text("No forecast hours remain for today.")
        case .unavailable: L10n.text("Forecast unavailable")
        case .ready: [hours.first?.temperature, hours.first?.conditions].compactMap { $0 }.joined(separator: ", ")
        }
    }

    public func useCurrentArea() async {
        guard !isLocating else { return }
        isLocating = true
        defer { isLocating = false }
        guard let area = await locate() else {
            locationUnavailable = true
            return
        }
        locationUnavailable = false
        if let previous = self.area, previous != area {
            clearHours()
            await source.discardForecast(for: previous)
        }
        self.area = area
        storeArea(area)
        await load()
    }

    public func removeArea() async {
        loadID = UUID()
        let removed = area
        area = nil
        isLoading = false
        locationUnavailable = false
        storeArea(nil)
        clearHours()
        if let removed { await source.discardForecast(for: removed) }
    }

    /// Restricts the ranked starts to the athlete's available period and planned run duration.
    public func setRunAvailability(start: Date, end: Date, durationMinutes: Int) {
        guard start < end, (15...240).contains(durationMinutes) else { return }
        runAvailabilityStart = start
        runAvailabilityEnd = end
        plannedRunDurationMinutes = durationMinutes
        if let preference = preference(start: start, end: end, durationMinutes: durationMinutes) {
            storeRunWindowPreference(preference)
        }
        updateRecommendedRunWindows()
    }

    /// Shows the stored forecast first, then asks the source, which only goes to the network when the stored one
    /// is stale. `forceRefresh` (pull to refresh) skips that freshness check, not the source's request budget.
    public func load(now: Date = .now, forceRefresh: Bool = false) async {
        let id = UUID()
        loadID = id
        let configured = await source.isConfigured()
        let active = await source.provider()
        guard loadID == id else { return }
        if active != provider {
            // Another provider's hours must not linger under this one's attribution.
            provider = active
            clearHours()
        }
        isConfigured = configured
        hasLoaded = true
        guard configured, let area else {
            if configured {
                let attempt = await source.reportMissingArea()
                guard loadID == id else { return }
                diagnosticAttemptID = attempt
                forecastOutcome = .failed(reason: .notConfigured)
            } else {
                diagnosticAttemptID = nil
                forecastOutcome = nil
            }
            isLoading = false
            clearHours()
            return
        }
        isLoading = true
        if hours.isEmpty, let stored = await source.cachedForecast(for: area) {
            guard loadID == id else { return }
            apply(stored, now: now)
        }
        let forecast = await source.forecast(for: area, forceRefresh: forceRefresh)
        guard loadID == id else { return }
        isLoading = false
        diagnosticAttemptID = forecast.attemptID
        forecastOutcome = forecast.outcome
        apply(forecast, now: now)
    }

    private func clearHours() {
        diagnosticAttemptID = nil
        forecastOutcome = nil
        updatedAt = nil
        currentRunHeatNote = nil
        hours = []
        hasForecastAfterToday = false
        forecastHours = []
        recommendedRunWindows = []
        runAvailabilityStart = nil
        runAvailabilityEnd = nil
        forecastIsStale = false
        dryWindows = []
        sunnyWindows = []
    }

    private func apply(_ forecast: WeatherForecast, now: Date) {
        // A failed refresh returns nothing: keep what is shown rather than blanking the screen.
        if forecast.hours.isEmpty, !hours.isEmpty { return }
        updatedAt = forecast.fetchedAt
        forecastIsStale = forecast.fetchedAt.map { now.timeIntervalSince($0) > 3 * 3_600 } ?? true
        apply(forecast.hours, now: now)
    }

    private func apply(_ forecast: [WeatherHour], now: Date) {
        guard let today = calendar.dateInterval(of: .day, for: now) else {
            clearHours()
            return
        }
        var seen: Set<Date> = []
        forecastHours = forecast
        let remaining = forecast.sorted { $0.date < $1.date }.filter {
            $0.date.addingTimeInterval($0.duration) > now && $0.date < today.end && seen.insert($0.date).inserted
        }
        hasForecastAfterToday = remaining.isEmpty && forecast.contains { $0.date >= today.end }
        currentRunHeatNote = remaining.first.flatMap {
            $0.date <= now ? RunHeatText.note(for: $0) : nil
        }
        hours = remaining.map(hour)
        let periods = periods(in: remaining, now: now, end: today.end)
        dryWindows = periods.dry
        sunnyWindows = periods.sunny
        if runAvailabilityStart == nil || runAvailabilityEnd == nil {
            if let preference = runWindowPreference,
               let availability = availability(for: preference, on: today.start) {
                runAvailabilityStart = max(now, availability.start)
                runAvailabilityEnd = availability.end
                plannedRunDurationMinutes = preference.durationMinutes
            } else {
                runAvailabilityStart = now
                runAvailabilityEnd = today.end
            }
        } else {
            runAvailabilityStart = max(now, runAvailabilityStart ?? now)
            runAvailabilityEnd = min(today.end, runAvailabilityEnd ?? today.end)
        }
        updateRecommendedRunWindows()
    }

    private func availability(for preference: RunWindowPreference, on day: Date) -> DateInterval? {
        guard preference.isValid, let interval = calendar.dateInterval(of: .day, for: day),
              let start = calendar.date(byAdding: .minute, value: preference.startMinute, to: interval.start),
              let end = preference.endMinute == 1_440
                ? interval.end
                : calendar.date(byAdding: .minute, value: preference.endMinute, to: interval.start),
              start < end else { return nil }
        return DateInterval(start: start, end: end)
    }

    private func preference(start: Date, end: Date, durationMinutes: Int) -> RunWindowPreference? {
        guard let day = calendar.dateInterval(of: .day, for: start), end <= day.end else { return nil }
        let startComponents = calendar.dateComponents([.hour, .minute], from: start)
        let endComponents = calendar.dateComponents([.hour, .minute], from: end)
        guard let startHour = startComponents.hour, let startMinute = startComponents.minute,
              let endHour = endComponents.hour, let endMinute = endComponents.minute else { return nil }
        let storedEnd = end >= day.end ? 1_440 : endHour * 60 + endMinute
        let result = RunWindowPreference(
            startMinute: startHour * 60 + startMinute, endMinute: storedEnd, durationMinutes: durationMinutes
        )
        return result.isValid ? result : nil
    }

    private func updateRecommendedRunWindows() {
        guard let start = runAvailabilityStart, let end = runAvailabilityEnd, start < end else {
            recommendedRunWindows = []
            return
        }
        recommendedRunWindows = RunWindowAdvice.rank(
            forecast: forecastHours,
            availability: DateInterval(start: start, end: end),
            duration: TimeInterval(plannedRunDurationMinutes * 60),
            isStale: forecastIsStale
        ).prefix(3).map(runSuggestion)
    }

    private func runSuggestion(_ window: RunWindowAdvice.Window) -> RunSuggestion {
        RunSuggestion(
            start: window.start, end: window.end,
            recommendation: recommendationText(window.recommendation),
            mainFactor: mainFactorText(window.reasons)
        )
    }

    private func recommendationText(_ recommendation: RunWindowAdvice.Recommendation) -> String {
        switch recommendation {
        case .useWindow: L10n.text("Best fit for your available time")
        case .easeEffort: L10n.text("Ease off and run by effort")
        case .deferOptionalRun: L10n.text("Consider moving indoors or postponing this optional run")
        case .weatherUnknown: L10n.text("Weather is incomplete or stale; check conditions before running")
        }
    }

    private func mainFactorText(_ reasons: [RunWindowAdvice.Reason]) -> String {
        if case let .heat(tier)? = reasons.first(where: { reason in
            if case .heat = reason { return true }
            return false
        }) {
            return heatFactorText(tier)
        }
        if reasons.contains(.staleForecast) { return L10n.text("Forecast may be stale") }
        if reasons.contains(.airQualityUnknown) { return L10n.text("Air quality unknown; not assumed favorable") }
        if reasons.contains(.forecastIncomplete) { return L10n.text("Forecast missing for part of the run") }
        if case let .airQuality(index)? = reasons.first(where: { reason in
            if case .airQuality = reason { return true }
            return false
        }) {
            return L10n.format("OpenWeather air quality {1} of 5", String(index))
        }
        if reasons.contains(.rainLikely) { return L10n.text("Rain likely during part of the run") }
        if reasons.contains(.dry) { return L10n.text("Low rain chance for the whole run") }
        return L10n.text("Cooler temperatures")
    }

    private func heatFactorText(_ tier: RunHeatContext.Tier) -> String {
        switch tier {
        case .warm: L10n.text("Warm conditions")
        case .runByEffort: L10n.text("Heat may affect pace")
        case .easeOff: L10n.text("High heat load")
        case .postpone: L10n.text("Extreme heat load")
        }
    }

    private func periods(in hours: [WeatherHour], now: Date, end: Date) -> Periods {
        let dry = hours.filter { isLikelyDry($0) }
        let sunny = dry.filter { $0.isDaylight == true && ($0.conditionCode == 800 || $0.conditionCode == 801) }
        return Periods(dry: windows(dry, now: now, end: end), sunny: windows(sunny, now: now, end: end))
    }

    private func isLikelyDry(_ hour: WeatherHour) -> Bool {
        guard let probability = hour.precipitationProbability, (0...0.25).contains(probability) else { return false }
        guard let code = hour.conditionCode else { return true }
        return (700...804).contains(code)
    }

    private func windows(_ hours: [WeatherHour], now: Date, end: Date) -> [Window] {
        var windows: [Window] = []
        for hour in hours {
            let start = max(now, hour.date)
            let stop = min(end, hour.date.addingTimeInterval(hour.duration))
            guard start < stop else { continue }
            if let previous = windows.last, previous.end == start {
                windows[windows.count - 1] = Window(start: previous.start, end: stop)
            } else {
                windows.append(Window(start: start, end: stop))
            }
        }
        return windows
    }

    private func hour(_ value: WeatherHour) -> Hour {
        let sky = sky(value.conditionCode, daylight: value.isDaylight)
        let temperature = value.temperatureCelsius.map { format.number($0, maxFractionDigits: 0) + " °C" }
        let precipitation = value.precipitationProbability
            .flatMap { (0...1).contains($0) ? $0 : nil }
            .map {
                let percentage = $0.formatted(.percent.precision(.fractionLength(0)).locale(format.locale))
                return L10n.format("Chance of precipitation {1}", percentage)
            }
        return Hour(
            id: value.date, temperature: temperature, conditions: sky?.text, precipitation: precipitation,
            airQuality: value.airQualityIndex.map { L10n.format("OpenWeather air quality {1} of 5", String($0)) },
            symbol: sky?.symbol ?? "cloud", sky: sky?.kind, heatNote: RunHeatText.note(for: value)
        )
    }

    private struct SkyInfo {
        let text: String
        let symbol: String
        let kind: Sky

        init(_ text: String, _ symbol: String, _ kind: Sky) {
            self.text = text
            self.symbol = symbol
            self.kind = kind
        }
    }

    private func sky(_ code: Int?, daylight: Bool?) -> SkyInfo? {
        guard let code else { return nil }
        let night = daylight == false
        switch code {
        case 200...299: return SkyInfo(L10n.text("Thunderstorms"), "cloud.bolt.rain", .thunderstorm)
        case 300...599: return SkyInfo(L10n.text("Rain or drizzle"), "cloud.rain", .rain)
        case 600...699: return SkyInfo(L10n.text("Snow"), "cloud.snow", .snow)
        case 700...799: return SkyInfo(L10n.text("Reduced visibility"), "cloud.fog", .fog)
        case 800: return SkyInfo(L10n.text("Clear sky"), night ? "moon.stars" : "sun.max", night ? .clearNight : .clear)
        case 801...802:
            return SkyInfo(L10n.text("Partly cloudy"), night ? "cloud.moon" : "cloud.sun",
                           night ? .partlyCloudyNight : .partlyCloudy)
        case 803...804: return SkyInfo(L10n.text("Cloudy"), "cloud", .cloudy)
        default: return nil
        }
    }
}
