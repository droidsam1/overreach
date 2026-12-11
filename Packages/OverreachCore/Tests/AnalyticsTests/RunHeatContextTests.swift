import Analytics
import Foundation
import Testing

@Suite("Run heat context")
struct RunHeatContextTests {
    // At saturation dew point equals air temperature, giving exact temperature + dew point fixtures.
    @Test(arguments: [130.99, 131, 150.99, 151, 180, 180.01])
    func tierBoundaries(sumFahrenheit: Double) {
        let celsius = (sumFahrenheit - 64) * 5 / 18
        let tier = RunHeatContext.tier(temperatureCelsius: celsius, humidityPercent: 100)
        let expected: RunHeatContext.Tier? = sumFahrenheit < 131 ? nil
            : sumFahrenheit < 151 ? .runByEffort : sumFahrenheit <= 180 ? .easeOff : .postpone
        #expect(tier == expected)
    }

    @Test func dewPointAndMissingHumidity() throws {
        let dewPoint = try #require(RunHeatContext.dewPointCelsius(temperature: 30, humidityPercent: 50))
        #expect(abs(dewPoint - 18.45) < 0.02)
        #expect(RunHeatContext.tier(temperatureCelsius: 24, humidityPercent: nil) == nil)
        #expect(RunHeatContext.tier(temperatureCelsius: 24.01, humidityPercent: nil) == .warm)
        #expect(RunHeatContext.tier(temperatureCelsius: 30, humidityPercent: 0) == .warm)
        #expect(RunHeatContext.tier(temperatureCelsius: 30, humidityPercent: 101) == .warm)
        #expect(RunHeatContext.tier(temperatureCelsius: .nan, humidityPercent: 50) == nil)
        #expect(RunHeatContext.tier(temperatureCelsius: nil, humidityPercent: 50) == nil)
        #expect(RunHeatContext.tier(temperatureCelsius: 30, humidityPercent: 1) == nil)
    }

    @Test func thresholdsAreConfigurable() {
        var configuration = RunHeatContext.Configuration()
        configuration.runByEffortSumFahrenheit = 120
        configuration.missingHumidityAboveCelsius = 22
        #expect(RunHeatContext.tier(temperatureCelsius: 17, humidityPercent: 100,
                                   configuration: configuration) == .runByEffort)
        #expect(RunHeatContext.tier(temperatureCelsius: 23, humidityPercent: nil,
                                   configuration: configuration) == .warm)
        #expect(RunHeatContext.evidence.key == "heat-run-context")
        #expect(RunHeatContext.evidence.level == .heuristic)
    }
}
