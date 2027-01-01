import Analytics
import Domain
import Foundation
import Observation
import PresentationKit

/// First use of the cycle screen: the situation and, in a natural cycle, the start of the last period.
@MainActor
@Observable
public final class CycleSetupModel: Identifiable {
    public var mode: CycleTrackingMode = .naturalCycle
    /// Off until the athlete says she knows the date: nothing is recorded from a default.
    public var knowsLastPeriod = false
    public var lastPeriodStart: Date
    /// Asked with menopause; `nil` is not answered.
    public var noPeriodForAYear: Bool?
    public private(set) var asksContraceptionStop = false
    public var knowsContraceptionStop = false
    public var contraceptionStop: Date
    public var stopDateRange: ClosedRange<Date> { min(stopEarliest, now())...now() }
    private var stopEarliest = Date.distantPast
    public private(set) var isLoaded = false
    public private(set) var isSaving = false
    public private(set) var errorMessage: String?

    public let modeOptions = CycleTrackingMode.allCases.filter { $0 != .off }
        .map { Option(value: $0, name: $0.displayName) }

    private let cycle: any CycleSource
    private var events: [MenstrualEvent] = []
    private var savedPause: CalendarDay?
    private var savedStop: CalendarDay?
    private let logs: any CycleLogRepository
    private let profiles: any ProfileRepository
    private let calendar: Calendar
    private let now: @Sendable () -> Date

    init(
        cycle: any CycleSource, logs: any CycleLogRepository, profiles: any ProfileRepository, calendar: Calendar,
        now: @escaping @Sendable () -> Date
    ) {
        self.cycle = cycle
        self.logs = logs
        self.profiles = profiles
        self.calendar = calendar
        self.now = now
        lastPeriodStart = now()
        contraceptionStop = now()
    }

    public var asksLastPeriodStart: Bool { mode == .naturalCycle }
    public var asksAboutLastPeriod: Bool { mode == .menopause }
    /// A start before a pause is not counted, so it is not offered.
    private var pauseEndsOnSave = false
    private var firstEligibleDate: Date {
        guard mode == .naturalCycle, pauseEndsOnSave else { return earliestDate }
        guard asksContraceptionStop && knowsContraceptionStop else {
            return CalendarDay(now(), calendar: calendar).startDate(in: calendar)
        }
        let stop = CalendarDay(contraceptionStop, calendar: calendar)
        return CycleHistory.firstStartAfterContraception(stop: stop, events: events, calendar: calendar)
            .startDate(in: calendar)
    }
    public var canOfferLastPeriod: Bool { firstEligibleDate <= now() }
    public var dateRange: ClosedRange<Date> { min(firstEligibleDate, now())...now() }
    private var earliestDate = Date.distantPast
    /// Says why earlier dates are not offered; `nil` without a pause.
    public var dateNote: String? {
        earliestDate == .distantPast
            ? nil : L10n.text("Dates before the end of a pause are not counted, so they are not offered.")
    }
    private var selectedStartCounts: Bool {
        guard asksLastPeriodStart && knowsLastPeriod && canOfferLastPeriod else { return true }
        guard canOfferLastPeriod, dateRange.contains(lastPeriodStart) else { return false }
        let day = CalendarDay(lastPeriodStart, calendar: calendar)
        let candidate = MenstrualEvent(day: day, isCycleStart: true)
        let proposed = events.filter { $0.day != day } + [candidate]
        let stop = asksContraceptionStop && knowsContraceptionStop
            ? CalendarDay(contraceptionStop, calendar: calendar) : nil
        let today = CalendarDay(now(), calendar: calendar)
        let pause = pauseEndsOnSave ? (stop ?? today) : savedPause
        let history = CycleHistory(
            events: proposed, pausedUntil: pause, contraceptionStopDay: pauseEndsOnSave ? stop : savedStop,
            on: today, calendar: calendar
        )
        return history.starts.contains(day)
    }

    public var selectionNote: String? {
        selectedStartCounts ? nil : L10n.text("This date cannot start a cycle. Choose another date or skip it.")
    }

    public var canSave: Bool { isLoaded && !isSaving && selectedStartCounts }

    /// What more records add.
    public var unlocks: [String] {
        [
            L10n.text("A date range for the next period appears after one complete cycle."),
            L10n.text("Regularity is worked out after 3 complete cycles."),
        ]
    }

    public func load() async {
        guard !isLoaded else { return }
        do {
            let profile = try await profiles.profile()
            guard !Task.isCancelled, !isLoaded else { return }
            if profile.cycleTracking != .off { mode = profile.cycleTracking }
            let today = CalendarDay(now(), calendar: calendar)
            let range = today.adding(days: -CycleRecord.years * 366, calendar: calendar)...today
            let reading = try? await cycle.cycleReading(in: range)
            events = reading?.events ?? []
            savedPause = profile.cyclePausedUntil
            savedStop = profile.contraceptionStopDay
            noPeriodForAYear = profile.noPeriodForAYear
            asksContraceptionStop = profile.mayAskContraceptionStop
            pauseEndsOnSave = !profile.isPregnantOrBreastfeeding
                && (profile.cyclePausePending || profile.cycleTracking == .hormonalContraception)
            if let bound = profile.cyclePausedUntil { stopEarliest = bound.startDate(in: calendar) }
            // A pause still pending ends with this save, today, unless the toggle keeps it going.
            let pausedUntil = profile.cyclePausePending && !profile.isPregnantOrBreastfeeding
                ? (asksContraceptionStop ? profile.cyclePausedUntil : CalendarDay(now(), calendar: calendar))
                : profile.cyclePausedUntil
            if let pausedUntil { earliestDate = pausedUntil.startDate(in: calendar) }
            if let stop = profile.contraceptionStopDay, !profile.cyclePausePending {
                let first = CycleHistory.firstStartAfterContraception(stop: stop, events: events, calendar: calendar)
                    .startDate(in: calendar)
                earliestDate = max(earliestDate, first)
            }
            isLoaded = true
            errorMessage = nil
        } catch is CancellationError {
            return
        } catch {
            errorMessage = L10n.text("Could not load your profile.")
        }
    }

    /// Returns whether both the situation and the date were saved.
    public func save() async -> Bool {
        guard canSave else { return false }
        isSaving = true
        defer { isSaving = false }
        let today = CalendarDay(now(), calendar: calendar)
        let savedFirstDate = firstEligibleDate
        let (mode, answer) = (mode, asksAboutLastPeriod ? noPeriodForAYear : nil)
        let stop = asksContraceptionStop && knowsContraceptionStop
            ? CalendarDay(contraceptionStop, calendar: calendar) : nil
        do {
            try await profiles.updateProfile { profile in
                profile.applyCyclePause(today: today)
                profile.cycleTracking = mode
                if let answer { profile.noPeriodForAYear = answer }
                profile.applyCyclePause(today: today, contraceptionStopped: stop)
            }
            // The profile is already saved if the separate log write fails. Keep the same boundary on retry.
            if mode == .naturalCycle {
                earliestDate = savedFirstDate
                savedPause = stop ?? (pauseEndsOnSave ? today : savedPause)
                savedStop = pauseEndsOnSave ? stop : savedStop
                pauseEndsOnSave = false
                asksContraceptionStop = false
            }
            if asksLastPeriodStart, knowsLastPeriod, canOfferLastPeriod, dateRange.contains(lastPeriodStart) {
                try await savePeriodStart(on: CalendarDay(lastPeriodStart, calendar: calendar))
            }
            errorMessage = nil
            return true
        } catch {
            errorMessage = L10n.text("Could not save your profile. Try again.")
            return false
        }
    }

    private func savePeriodStart(on day: CalendarDay) async throws {
        var log = try await logs.cycleLogs(in: day...day).first ?? CycleDayLog(day: day)
        log.isPeriodStart = true
        // A start day is a day with bleeding.
        if log.flow == .noFlow || log.flow == .spotting { log.flow = .unspecified }
        try await logs.save(log)
    }
}
