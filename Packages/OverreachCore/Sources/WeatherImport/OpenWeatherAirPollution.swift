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

    public static func decode(_ data: Data) throws -> [WeatherHour] {
        try JSONDecoder().decode(AirPollutionReply.self, from: data).list.compactMap { item in
            guard let aqi = item.main.aqi, (1...5).contains(aqi) else { return nil }
            return WeatherHour(date: Date(timeIntervalSince1970: item.timestamp), airQualityIndex: aqi)
        }.sorted { $0.date < $1.date }
    }

    /// Merges only valid AQI values into matching forecast periods; unmatched weather stays explicitly unknown.
    public static func merging(_ air: [WeatherHour], into weather: [WeatherHour]) -> [WeatherHour] {
        weather.map { hour in
            let match = air.min {
                abs($0.date.timeIntervalSince(hour.date)) < abs($1.date.timeIntervalSince(hour.date))
            }
            guard let match,
                  abs(match.date.timeIntervalSince(hour.date)) <= max(3_600, hour.duration / 2) else {
                return hour
            }
            return WeatherHour(
                date: hour.date, temperatureCelsius: hour.temperatureCelsius, humidityPercent: hour.humidityPercent,
                windMetersPerSecond: hour.windMetersPerSecond, conditionCode: hour.conditionCode,
                precipitationProbability: hour.precipitationProbability, airQualityIndex: match.airQualityIndex,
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
