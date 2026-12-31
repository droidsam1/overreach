@testable import PresentationKit
import Testing

struct WeekReplanLocalizationTests {
    @Test func translatedTradeoffCanReorderSessionMinutesAndDate() {
        let spanish = "El {3}, {1} cede {2} min."
        let galician = "O {3}, {1} cede {2} min."
        let values = ["Tempo", "30", "Monday"]
        #expect(L10n.fill(spanish, with: values) == "El Monday, Tempo cede 30 min.")
        #expect(L10n.fill(galician, with: values) == "O Monday, Tempo cede 30 min.")
    }
}
