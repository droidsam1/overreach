import Domain
import PresentationKit

enum WeatherSetupMessage {
    static func text(_ outcome: DiagnosticOutcome) -> String {
        switch outcome {
        case .failed(reason: .rateLimited): L10n.text("Weather request limit reached. Try again later.")
        case .failed(reason: .decoding): L10n.text("The weather response could not be read. Try again later.")
        case .failed(reason: .permissionDenied): L10n.text("OpenWeather rejected the key. Check your weather settings.")
        default: L10n.text("Could not reach OpenWeather. Check your connection and try again.")
        }
    }
}
