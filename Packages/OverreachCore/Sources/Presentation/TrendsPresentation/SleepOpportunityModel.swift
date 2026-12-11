import Analytics
import Domain
import Foundation
import Observation
import PresentationKit

/// A one-time sleep window chosen by the athlete. No training assignments or alarms are edited.
@MainActor
@Observable
public final class SleepOpportunityModel {
    public enum Step: Equatable {
        case hidden, available, question, editing, saved
    }

    public struct Window: Equatable, Codable, Sendable {
        public let plannedBedtime: Date
        public let earlierBedtime: Date
        public let fixedWakeUp: Date
        public let extraMinutes: Int
    }

    /// Device-local only. Record that the question was closed without storing the athlete's answer.
    public struct StoredWeek: Equatable, Codable, Sendable {
        public let start: CalendarDay
        public let window: Window?
    }

    public struct Reading {
        public let summary: String
        public let coverage: [String]
        public let evidence: String

        init(_ finding: SleepDurationChange.Finding, calendar: Calendar, locale: Locale) {
            let recent = finding.recentWindow
            let baseline = finding.baselineWindow
            summary = L10n.format(
                "Median recorded sleep was {1} in the last week and {2} in the preceding four weeks.",
                WeeklySleepCard.duration(recent.medianSeconds / 3_600),
                WeeklySleepCard.duration(baseline.medianSeconds / 3_600)
            )
            let date = Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, timeZone: calendar.timeZone)
            func period(_ window: SleepDurationChange.Window) -> String {
                let first = window.startDay.startDate(in: calendar)
                let last = window.endDay.startDate(in: calendar)
                let days = (calendar.dateComponents([.day], from: first, to: last).day ?? 0) + 1
                return L10n.format(
                    "{1}–{2}: {3} of {4} nights", first.formatted(date), last.formatted(date),
                    String(window.nightsWithData), String(days)
                )
            }
            coverage = [finding.source.displayName, period(recent), period(baseline)]
            evidence = L10n.format("Evidence: {1}", finding.evidence.level.displayName)
        }
    }

    public private(set) var step: Step = .hidden
    public private(set) var reading: Reading?
    public private(set) var feedback: String?
    public private(set) var plannedBedtime = Date.distantFuture
    public private(set) var fixedWakeUp = Date.distantFuture
    public private(set) var extraMinutes = 30
    public private(set) var fitsSchedule = false
    public var disclaimer: String { HealthAdviceText.disclaimer }
    public let minuteOptions = [30, 45, 60]

    private var storedWeek: StoredWeek?
    private var weekStart: CalendarDay?
    private let persist: @MainActor (StoredWeek) -> Void
    private var calendar: Calendar = .current
    private var now = Date.distantPast
    private var scheduledDays: Set<CalendarDay> = []

    public init(storedWeek: StoredWeek? = nil, persist: @escaping @MainActor (StoredWeek) -> Void = { _ in }) {
        self.storedWeek = storedWeek
        self.persist = persist
    }

    func update(
        finding: SleepDurationChange.Finding?, canOffer: Bool, scheduledDays: Set<CalendarDay>,
        now: Date, display: (calendar: Calendar, locale: Locale)
    ) {
        let calendar = display.calendar
        let start = calendar.dateInterval(of: .weekOfYear, for: now)?.start ?? now
        let currentWeek = CalendarDay(start, calendar: calendar)
        let sameWeek = weekStart == currentWeek
        weekStart = currentWeek
        self.now = now
        self.calendar = calendar
        if self.scheduledDays != scheduledDays { fitsSchedule = false }
        self.scheduledDays = scheduledDays
        reading = finding.map { Reading($0, calendar: calendar, locale: display.locale) }
        if !sameWeek { feedback = nil }
        if let window = storedWeek?.window, window.fixedWakeUp > now {
            step = .saved
        } else if finding == nil || !canOffer || storedWeek?.start == currentWeek {
            step = .hidden
        } else if !sameWeek || (step != .question && step != .editing) {
            step = .available
        }
    }

    public func review() {
        guard step == .available else { return }
        feedback = nil
        step = .question
    }

    public func schedulingRestrictsSleep() {
        guard step == .question else { return }
        let bedtime = calendar.nextDate(
            after: now.addingTimeInterval(60 * 60), matching: DateComponents(hour: 23, minute: 0),
            matchingPolicy: .nextTime
        ) ?? now.addingTimeInterval(2 * 60 * 60)
        plannedBedtime = bedtime
        fixedWakeUp = calendar.nextDate(
            after: bedtime, matching: DateComponents(hour: 7, minute: 0), matchingPolicy: .nextTime
        ) ?? bedtime.addingTimeInterval(8 * 60 * 60)
        extraMinutes = 30
        fitsSchedule = false
        step = .editing
    }

    public func setPlannedBedtime(_ value: Date) {
        guard step == .editing, value != plannedBedtime else { return }
        plannedBedtime = value
        fitsSchedule = false
    }

    public func setFixedWakeUp(_ value: Date) {
        guard step == .editing, value != fixedWakeUp else { return }
        fixedWakeUp = value
        fitsSchedule = false
    }

    public func setExtraMinutes(_ value: Int) {
        guard step == .editing, minuteOptions.contains(value), value != extraMinutes else { return }
        extraMinutes = value
        fitsSchedule = false
    }

    public func setFitsSchedule(_ value: Bool) {
        guard step == .editing, proposedWindow != nil else { return }
        fitsSchedule = value
    }

    public var preview: Window? {
        switch step {
        case .saved: storedWeek?.window
        case .editing: proposedWindow
        default: nil
        }
    }

    private var proposedWindow: Window? {
        let earlier = plannedBedtime.addingTimeInterval(-TimeInterval(extraMinutes * 60))
        let duration = fixedWakeUp.timeIntervalSince(earlier)
        guard earlier >= now, fixedWakeUp > plannedBedtime, duration < 24 * 60 * 60 else { return nil }
        return Window(
            plannedBedtime: plannedBedtime, earlierBedtime: earlier,
            fixedWakeUp: fixedWakeUp, extraMinutes: extraMinutes
        )
    }

    /// Training plans have dates without start times. Ask the athlete to check the time when a date overlaps.
    public var hasPlannedTraining: Bool {
        guard let window = proposedWindow, step == .editing else { return false }
        let bedtime = CalendarDay(window.earlierBedtime, calendar: calendar)
        let wakeDay = CalendarDay(window.fixedWakeUp, calendar: calendar)
        return scheduledDays.contains { (bedtime...wakeDay).contains($0) }
    }

    public var canConfirm: Bool {
        step == .editing && proposedWindow != nil && fitsSchedule
    }

    public func confirm(now: Date = .now) {
        guard let weekStart, step == .editing else { return }
        self.now = max(self.now, now)
        guard canConfirm, let window = proposedWindow else { return }
        store(StoredWeek(start: weekStart, window: window))
        feedback = nil
        step = .saved
    }

    public func enoughOpportunity() {
        guard step == .question else { return }
        dismiss(with: L10n.text("Review closed for this week."))
    }

    public func skip() {
        guard step == .question else { return }
        dismiss(with: nil)
    }

    public func noPracticalChange() {
        guard step == .editing else { return }
        dismiss(with: L10n.text("You can leave this week as it is."))
    }

    public func undo() {
        guard step == .saved else { return }
        dismiss(with: L10n.text("Sleep window removed."))
    }

    private func dismiss(with message: String?) {
        guard let weekStart else { return }
        store(StoredWeek(start: weekStart, window: nil))
        feedback = message
        step = .hidden
    }

    private func store(_ state: StoredWeek) {
        guard storedWeek != state else { return }
        storedWeek = state
        persist(state)
    }
}
