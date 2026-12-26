import Domain
import Fixtures
import Foundation
import SettingsPresentation
import Testing

@MainActor
@Suite("Next-set settings")
struct NextSetSettingsTests {
    @Test func recordingIsOnAndAutomaticAdjustmentOffUntilChosen() async throws {
        let store = TestStore()
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let model = TrainingSettingsModel(profiles: store, clock: { now })
        await model.load()
        #expect(model.recordsRecommendations && !model.autoAdjustsNextSet)

        await model.setRecordsRecommendations(false)
        await model.setAutoAdjustsNextSet(true)
        var profile = try await store.profile()
        #expect(profile.recommendationRecording == false && profile.recommendationRecordingTurnedOnAt == nil)
        #expect(profile.automaticNextSetAdjustment == true)

        await model.setRecordsRecommendations(true)
        profile = try await store.profile()
        #expect(profile.recommendationRecordingTurnedOnAt == now)
        #expect(model.recordsRecommendations && model.autoAdjustsNextSet)
    }
}
