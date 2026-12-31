import Domain
import Foundation
import Observation
import PresentationKit
import TrainingServices

@MainActor
@Observable
public final class BodyMassSettingsModel {
    public private(set) var isEnabled = false
    public private(set) var fuellingContext = FuellingContextSettings()
    public private(set) var tracksNaturalCycle = false
    public var cycleCoverageDate: Date {
        (fuellingContext.cycleRecordsCompleteFrom ?? today()).startDate(in: calendar)
    }
    public var fuellingHelp: String { FuellingGuidance.help }
    public private(set) var isIntentionalChange = false
    public private(set) var isLoaded = false
    public private(set) var isWorking = false
    public private(set) var status: String?
    public private(set) var errorMessage: String?
    private let profiles: any ProfileRepository
    private let source: any BodyMassSource
    private let today: @Sendable () -> CalendarDay
    private let calendar: Calendar

    public init(
        profiles: any ProfileRepository, source: any BodyMassSource,
        today: @escaping @Sendable () -> CalendarDay = { CalendarDay(Date()) }, calendar: Calendar = .current
    ) {
        self.profiles = profiles
        self.source = source
        self.today = today
        self.calendar = calendar
    }

    public var canEdit: Bool { isLoaded && !isWorking }

    public func load() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        errorMessage = nil
        do {
            try await refresh()
        } catch {
            status = nil
            errorMessage = L10n.text("Could not load body-mass settings. Try again.")
        }
    }

    public func setEnabled(_ enabled: Bool) async {
        guard canEdit else { return }
        isWorking = true
        defer { isWorking = false }
        status = nil
        errorMessage = nil
        do {
            // HealthKit cannot disclose whether read access was granted. Empty data is a normal result.
            if enabled { try await source.requestBodyMassAccess() }
            try await profiles.updateProfile { $0.bodyMassTrendEnabled = enabled }
            try await refresh()
        } catch {
            errorMessage = L10n.text("Could not update body-mass settings. Try again.")
        }
    }

    public func setIntentionalChange(_ intentional: Bool) async {
        guard canEdit && isEnabled else { return }
        isWorking = true
        defer { isWorking = false }
        status = nil
        errorMessage = nil
        do {
            // Today plus the following 55 days is eight whole weeks, including today.
            let until = intentional ? today().adding(days: 55, calendar: calendar) : nil
            try await profiles.updateProfile { $0.intentionalWeightChangeUntil = until }
            try await refresh()
        } catch {
            errorMessage = L10n.text("Could not update body-mass settings. Try again.")
        }
    }

    public func setCuesDisabled(_ value: Bool) async {
        await updateContext { $0.cuesDisabled = value }
    }

    public func setNeedsClinician(_ value: Bool) async {
        await updateContext { $0.needsClinician = value }
    }

    public func setCycleCoverage(_ date: Date?) async {
        let day = date.map { min(CalendarDay($0, calendar: calendar), today()) }
        await updateContext { $0.cycleRecordsCompleteFrom = day }
    }

    public func setPreviouslyIrregular(_ value: Bool) async {
        await updateContext { $0.previouslyIrregular = value }
    }

    public func setPregnancyOrBreastfeeding(_ value: Bool) async {
        await updateContext { $0.pregnancyOrBreastfeeding = value }
    }

    private func updateContext(_ update: @escaping @Sendable (inout FuellingContextSettings) -> Void) async {
        guard canEdit else { return }
        isWorking = true
        defer { isWorking = false }
        errorMessage = nil
        do {
            let day = today()
            try await profiles.updateProfile { profile in
                profile.applyCyclePause(today: day)
                var context = profile.fuellingContext ?? .init()
                update(&context)
                // Saying she is pregnant or breastfeeding makes an earlier "no period for a year" obsolete.
                if context.pregnancyOrBreastfeeding && !profile.isPregnantOrBreastfeeding {
                    profile.noPeriodForAYear = nil
                }
                profile.fuellingContext = context
                profile.applyCyclePause(today: day)
            }
            try await refresh()
        } catch {
            errorMessage = L10n.text("Could not update body-mass settings. Try again.")
        }
    }

    private func refresh() async throws {
        let profile = try await profiles.profile()
        let day = today()
        fuellingContext = profile.fuellingContext ?? .init()
        tracksNaturalCycle = profile.usesCyclePhase
        isEnabled = profile.bodyMassTrendEnabled == true
        isIntentionalChange = profile.intentionalWeightChangeUntil.map { day <= $0 } ?? false
        isLoaded = true
        status = nil
        guard isEnabled else { return }
        guard !isIntentionalChange else {
            status = L10n.text("Body-mass context is paused for your intentional weight change.")
            return
        }
        let trend = try await BodyMassContext(source: source).trend(profile: profile, on: day, calendar: calendar)
        status = trend == nil
            ? L10n.text("A trend needs at least four readings across the last two fortnights in Apple Health.")
            : L10n.text("A smoothed body-mass trend is available for recovery context.")
    }
}
