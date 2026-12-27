import Domain
import Foundation
import SettingsPresentation
import Testing

private actor ServerStore: ModelServerStore {
    var configuration: ModelServerConfiguration?
    func load() -> ModelServerConfiguration? { configuration }
    func save(_ configuration: ModelServerConfiguration) { self.configuration = configuration }
    func remove() { configuration = nil }
}

@MainActor
struct ModelServerSettingsTests {
    @Test func verifiesBeforeSavingAndRemovesConfiguration() async {
        let store = ServerStore()
        let settings = ModelServerSettingsModel(store: store) { _, _ in ["second", "first"] }
        settings.address = "http://example.com"
        await settings.check()
        #expect(!settings.canSave)
        settings.address = "https://example.com"
        settings.token = "secret"
        await settings.check()
        #expect(settings.models == ["first", "second"])
        settings.model = "second"
        #expect(settings.canSave)
        settings.token = "changed"
        #expect(!settings.canSave)
        settings.token = "secret"
        await settings.save()
        #expect(await store.load()?.model == "second")
        #expect(await store.load()?.token == "secret")
        let restored = ModelServerSettingsModel(store: store) { _, _ in [] }
        await restored.load()
        #expect(restored.isConnected)
        await restored.disconnect()
        #expect(await store.load() == nil)
    }

    @Test func reportsMissingModelsAndFailures() async {
        let empty = ModelServerSettingsModel(store: ServerStore()) { _, _ in [] }
        empty.address = "https://example.com"
        await empty.check()
        #expect(empty.message != nil)
        #expect(!empty.canSave)
        for error in [LLMError.tls, .transport, .httpStatus(401)] {
            let settings = ModelServerSettingsModel(store: ServerStore()) { _, _ in throw error }
            settings.address = "https://example.com"
            await settings.check()
            #expect(settings.message != nil)
            #expect(!settings.canSave)
        }
    }
}
