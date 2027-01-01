import Domain
import Foundation
import Testing

@testable import Persistence

struct DeviceChoiceStoreTests {
    @Test func preservesExistingJSONAndUnreadableValues() throws {
        let suite = "DeviceChoiceStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = DeviceChoiceStore<[String: Bool]>(defaults: defaults, key: "choices")
        let existing = Data(#"{"run":true}"#.utf8)
        defaults.set(existing, forKey: "choices")
        #expect(store.read() == ["run": true])
        #expect(store.save(["run": false]))
        #expect(store.read() == ["run": false])
        let damaged = Data("invalid".utf8)
        defaults.set(damaged, forKey: "choices")
        #expect(store.read() == nil)
        #expect(!store.save([:]))
        #expect(defaults.data(forKey: "choices") == damaged)
        store.remove()
        #expect(store.save([:]))
    }

    @Test func preservesUnexpectedStoredType() throws {
        let suite = "DeviceChoiceStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("legacy", forKey: "choice")
        let store = DeviceChoiceStore<String>(defaults: defaults, key: "choice")
        #expect(!store.save("new"))
        #expect(defaults.string(forKey: "choice") == "legacy")
    }

    @Test func readsLegacyMatchChoicesAndNativeDefaults() throws {
        let suite = "DeviceChoiceStoreTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let legacy = Data(#"[{"garminID":"g","appleHealthID":"a"},"linked"]"#.utf8)
        defaults.set(legacy, forKey: "history.runMatchChoices")
        let choices = DeviceChoiceStore<[RunMatchPair: RunMatchChoice]>(
            defaults: defaults, key: "history.runMatchChoices"
        )
        let pair = RunMatchPair(garminID: "g", appleHealthID: "a")
        #expect(choices.read()?[pair] == .linked)
        #expect(choices.save([pair: .separate]))
        let decoded = try JSONDecoder().decode([RunMatchPair: RunMatchChoice].self, from: #require(
            defaults.data(forKey: "history.runMatchChoices")
        ))
        #expect(decoded[pair] == .separate)

        defaults.set([12.5, 42.0], forKey: "today.weather.area")
        let area = DeviceChoiceStore<[Double]>(defaults: defaults, key: "today.weather.area", format: .defaults)
        #expect(area.read() == [12.5, 42.0])
        #expect(area.save([13.0, 43.0]))
        #expect(defaults.array(forKey: "today.weather.area") as? [Double] == [13.0, 43.0])
    }

}
