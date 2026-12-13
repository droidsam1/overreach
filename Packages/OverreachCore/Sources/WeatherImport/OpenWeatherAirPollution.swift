import Domain
import Foundation

/// OpenWeather Air Pollution API forecast. AQI is OpenWeather's categorical 1–5 scale, not a local AQI scale.
public enum OpenWeatherAirPollution {
    public static func forecastURL(for area: WeatherArea, key: String) -> URL? {
        url(path: "/data/2.5/air_pollution/forecast", area: area, key: key)
    }

    public static func currentURL(for area: WeatherArea, key: String) -> URL? {
        url(path: "/data/2.5/air_pollution", area: area, key: key)
    }

    public static func historyURL(for area: WeatherArea, at date: Date, key: String) -> URL? {
        let timestamp = date.timeIntervalSince1970
        guard timestamp.isFinite, abs(timestamp) < Double(Int.max - 3_600) else { return nil }
        let start = Int((timestamp / 3_600).rounded(.down)) * 3_600
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.openweathermap.org"
        components.path = "/data/2.5/air_pollution/history"
        components.queryItems = [
            URLQueryItem(name: "lat", value: String(area.latitude)),
            URLQueryItem(name: "lon", value: String(area.longitude)),
            URLQueryItem(name: "start", value: String(start)),
            URLQueryItem(name: "end", value: String(start + 3_600)),
            URLQueryItem(name: "appid", value: key),
        ]
        return components.url
    }

    public static func decode(_ data: Data) throws -> [WeatherHour] {
        try JSONDecoder().decode(AirPollutionReply.self, from: data).list.compactMap { item in
            guard let aqi = item.main.aqi, (1...5).contains(aqi) else { return nil }
            return WeatherHour(date: Date(timeIntervalSince1970: item.timestamp), airQualityIndex: aqi)
        }.sorted { $0.date < $1.date }
    }

    /// Merges only valid AQI values into matching forecast periods; unmatched weather stays explicitly unknown.
    /// Three-hour forecast periods use the maximum pollution category observed during the entire period.
    public static func merging(_ air: [WeatherHour], into weather: [WeatherHour]) -> [WeatherHour] {
        weather.map { hour in
            let end = hour.date.addingTimeInterval(hour.duration)
            let values = air.filter { $0.date >= hour.date && $0.date < end }.compactMap(\.airQualityIndex)
            guard let aqi = values.max() else {
                return hour
            }
            return WeatherHour(
                date: hour.date, temperatureCelsius: hour.temperatureCelsius, humidityPercent: hour.humidityPercent,
                windMetersPerSecond: hour.windMetersPerSecond, conditionCode: hour.conditionCode,
                precipitationProbability: hour.precipitationProbability, airQualityIndex: aqi,
                isDaylight: hour.isDaylight, durationSeconds: hour.durationSeconds
            )
        }
    }

    private static func url(path: String, area: WeatherArea, key: String) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.openweathermap.org"
        components.path = path
        components.queryItems = [
            URLQueryItem(name: "lat", value: String(area.latitude)),
            URLQueryItem(name: "lon", value: String(area.longitude)),
            URLQueryItem(name: "appid", value: key),
        ]
        return components.url
    }
}

private struct AirPollutionReply: Decodable {
    let list: [AirPollutionItem]
}

private struct AirPollutionItem: Decodable {
    let timestamp: Double
    let main: AirPollutionMain
    enum CodingKeys: String, CodingKey { case timestamp = "dt", main }
}

private struct AirPollutionMain: Decodable {
    let aqi: Int?
}
