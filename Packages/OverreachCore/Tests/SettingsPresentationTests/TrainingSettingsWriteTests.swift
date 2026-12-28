import Domain
import Fixtures
import Foundation
import SettingsPresentation
import Testing

@MainActor
@Suite("Training settings keep profile changes made elsewhere")
struct TrainingSettingsWriteTests {
    @Test func interleavedWritesAreBothKept() async {
        let profiles = InterleavingProfiles()
        let model = TrainingSettingsModel(profiles: profiles)
        await model.load()
        await profiles.writeAfterNextRead { $0.sex = .female }

        await model.setWeightUnit(.pounds)

        let stored = await profiles.profile()
        #expect(stored.weightUnit == .pounds)
        #expect(stored.sex == .female)
    }
}
