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
}
