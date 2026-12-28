import Domain
import Foundation
import Observation
import PresentationKit

@MainActor
@Observable
public final class TrainingSettingsModel {
    public private(set) var weightUnit = WeightUnit.kilograms
    public private(set) var countsBreaksAutomatically = true
    public private(set) var recordsRecommendations = true
    public private(set) var autoAdjustsNextSet = false
    public private(set) var canEditSettings = false
    public private(set) var errorMessage: String?

    public var sectionTitle: String { L10n.text("Training") }
    public var breaksTitle: String { L10n.text("Count breaks as rest automatically") }
    public var breaksDetail: String {
        L10n.text("A week without recorded strength workouts or runs counts as rest for that discipline.")
    }

    public var suggestionsTitle: String { L10n.text("Next-set suggestions") }
    public var autoAdjustTitle: String { L10n.text("Adjust the next set automatically") }
    public var recordingTitle: String { L10n.text("Record what you do with suggestions") }
    public var suggestionsDetail: String {
        L10n.text(
            "New workouts start with your automatic choice, and you can change it during a workout. Recorded "
                + "outcomes stay with your workouts and backups; turning recording off keeps those already saved."
        )
    }

    private var isWorking = false
    private let profiles: any ProfileRepository
    private let clock: @Sendable () -> Date

    public init(profiles: any ProfileRepository, clock: @escaping @Sendable () -> Date = { Date() }) {
        self.profiles = profiles
        self.clock = clock
    }

    public func load() async {
        guard !isWorking else { return }
        isWorking = true
        canEditSettings = false
        defer { isWorking = false }
        do {
            show(try await profiles.profile())
            errorMessage = nil
            canEditSettings = true
        } catch {
            errorMessage = L10n.text("Could not load training settings.")
        }
    }

    public func setCountsBreaksAutomatically(_ enabled: Bool) async {
        guard enabled != countsBreaksAutomatically else { return }
        await save { $0.countsBreaksAutomatically = enabled }
    }

    public func setWeightUnit(_ unit: WeightUnit) async {
        guard unit != weightUnit else { return }
        await save { $0.weightUnit = unit }
    }

    public func setRecordsRecommendations(_ enabled: Bool) async {
        guard enabled != recordsRecommendations else { return }
        let now = clock()
        await save { $0.setRecordsRecommendations(enabled, at: now) }
    }

    public func setAutoAdjustsNextSet(_ enabled: Bool) async {
        guard enabled != autoAdjustsNextSet else { return }
        await save { $0.automaticNextSetAdjustment = enabled }
    }

    private func save(_ change: @escaping @Sendable (inout AthleteProfile) -> Void) async {
        guard canEditSettings else { return }
        isWorking = true
        canEditSettings = false
        defer {
            isWorking = false
            canEditSettings = true
        }
        do {
            try await profiles.updateProfile { change(&$0) }
            // The write succeeded: a failed re-read must not report it as lost.
            if let stored = try? await profiles.profile() { show(stored) }
            errorMessage = nil
        } catch {
            errorMessage = L10n.text("Could not save training settings. Try again.")
        }
    }

    private func show(_ profile: AthleteProfile) {
        countsBreaksAutomatically = profile.countsBreaksAutomatically
        weightUnit = profile.weightUnit
        recordsRecommendations = profile.recordsRecommendations
        autoAdjustsNextSet = profile.autoAdjustsNextSet
    }
}
