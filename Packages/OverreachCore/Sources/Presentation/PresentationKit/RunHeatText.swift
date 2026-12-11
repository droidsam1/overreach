import Analytics
import Domain

/// Shared wording for forecast and recorded-run context, with the evidence label and advice disclaimer.
public enum RunHeatText {
    public static func note(for hour: WeatherHour) -> String? {
        guard let tier = RunHeatContext.tier(
            temperatureCelsius: hour.temperatureCelsius, humidityPercent: hour.humidityPercent
        ) else { return nil }
        let advice = switch tier {
        case .warm: L10n.text("It is warm. Run by effort; humidity is unavailable for a pace estimate.")
        case .runByEffort: L10n.format("Heat may slow your pace by about {1}; run by effort.", "2–3%")
        case .easeOff: L10n.format("Heat may slow your pace by about {1}; ease off.", "4–6%")
        case .postpone: L10n.text("For an outdoor run in this heat, postpone or move indoors.")
        }
        return L10n.text("Heat context (heuristic)") + ": " + advice + " " + HealthAdviceText.disclaimer
    }
}
