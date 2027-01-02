import Analytics
import Domain
import Foundation
import Observation
import PresentationKit

/// The cycle month calendar: logged periods and the predicted range. Fertile days come only from an LH
/// test.
@MainActor
@Observable
public final class CycleCalendarModel {
    public struct Day: Equatable, Sendable, Identifiable {
        public let id: CalendarDay
        public let number: String
        public let isPeriod: Bool
        /// In the estimated range of the next period, without a logged period.
        public let isPredicted: Bool
        /// In the fertile window a logged LH test gives.
        public let isFertile: Bool
        /// Something else is logged: spotting, no bleeding, symptoms or a note.
        public let hasEntry: Bool
        public let isToday: Bool
        public let isFuture: Bool
        public let accessibilityLabel: String
    }

    public struct Weekday: Equatable, Sendable, Identifiable {
        public let id: Int
        public let symbol: String
        public let name: String
    }

    public struct Screen: Equatable, Sendable {
        public let title: String
        /// Blank cells before the first day (Monday first).
        public let leadingBlanks: Int
        public let days: [Day]
        public let canShowNextMonth: Bool
        /// The predicted range in words, with its evidence level; `nil` without one.
        public let prediction: String?
        public let predictionEvidence: String?
        public let fertile: CycleFertility?
        public let notice: String?

        /// The list shown instead of the grid: latest first, without future days that say nothing.
        public var agendaDays: [Day] {
            days.filter { !$0.isFuture || $0.isPredicted || $0.isFertile }.reversed()
        }
    }

    public enum State: Equatable, Sendable {
        case loading
        case trackingOff
        case ready(Screen)
        case failed(String)
    }

    public private(set) var state: State = .loading
    public var disclaimer: String { HealthAdviceText.disclaimer }
    public var contraceptionWarning: String { L10n.text("Not contraception: no day is shown as safe.") }

    public var weekdays: [Weekday] {
        MonthGrid.weekdays(calendar: calendar, locale: locale).enumerated().map {
            Weekday(id: $0.offset, symbol: $0.element.symbol, name: $0.element.name)
        }
    }

    private let cycle: any CycleSource
    private let logs: any CycleLogRepository
    private let profiles: any ProfileRepository
    private let calendar: Calendar
    private let locale: Locale
    private let now: @Sendable () -> Date
    private var month: CalendarDay
    private var record: CycleRecord?
    private var loads = 0

    /// - Parameter month: any day of the month shown first; today's by default.
    init(
        cycle: any CycleSource, logs: any CycleLogRepository, profiles: any ProfileRepository,
        calendar: Calendar, locale: Locale, now: @escaping @Sendable () -> Date, month: CalendarDay? = nil
    ) {
        self.cycle = cycle
        self.logs = logs
        self.profiles = profiles
        self.calendar = calendar
        self.locale = locale
        self.now = now
        self.month = MonthGrid.firstDay(of: month ?? CalendarDay(now(), calendar: calendar))
    }

    public func load() async {
        loads += 1
        let load = loads
        do {
            let result = try await CycleRecord.load(
                cycle: cycle, logs: logs, profiles: profiles,
                today: CalendarDay(now(), calendar: calendar), calendar: calendar
            )
            guard load == loads, !Task.isCancelled else { return }
            record = result
            if result == nil { state = .trackingOff } else { show() }
        } catch is CancellationError {
            return
        } catch {
            guard load == loads else { return }
            record = nil
            state = .failed(L10n.text("Could not load your cycle log."))
        }
    }

    public func showPreviousMonth() {
        month = MonthGrid.month(month, adding: -1, calendar: calendar)
        show()
    }

    public func showNextMonth() {
        guard case .ready(let screen) = state, screen.canShowNextMonth else { return }
        month = MonthGrid.month(month, adding: 1, calendar: calendar)
        show()
    }

    /// The log sheet of a day up to today; `nil` for a future one.
    public func logModel(for day: CalendarDay) -> CycleLogModel? {
        guard day <= CalendarDay(now(), calendar: calendar) else { return nil }
        return CycleLogModel(day: day, logs: logs, cycle: cycle, profiles: profiles, dayText: fullDate(day))
    }

    private func show() {
        guard let record else { return }
        let history = record.history(calendar: calendar)
        let forecast = NextPeriodPrediction.predict(
            history: history, birthYear: record.profile.birthYear, mode: record.profile.cycleTracking,
            pregnancyOrBreastfeeding: record.profile.isPregnantOrBreastfeeding, calendar: calendar
        )
        let predicted: NextPeriodPrediction.Range? =
            if record.isNaturalCycle, case .range(let value) = forecast.result { value } else { nil }
        let range = predicted?.dates
        let dates = CycleDateText(calendar: calendar, locale: locale)
        let fertile = CycleFertility(record, history: history, dates: dates, calendar: calendar)
        let periods = Set(record.reading.events.map(\.day))
        let entries = Set(record.logs.filter(Self.hasSheetAnswer).map(\.day))
        let spotting = Set(record.logs.filter { $0.flow == .spotting }.map(\.day))
        let days = MonthGrid.days(of: month, calendar: calendar).map { day in
            let isPeriod = periods.contains(day)
            let isPredicted = !isPeriod && range?.contains(day) == true
            let hasEntry = !isPeriod && entries.contains(day)
            let isFertile = fertile?.days?.contains(day) == true
            var parts = [fullDate(day)]
            if day == record.today { parts.append(L10n.text("Today")) }
            if isPeriod { parts.append(L10n.text("Logged period")) }
            if isPredicted { parts.append(L10n.text("Predicted period range")) }
            if isFertile, let label = fertile?.dayLabel { parts.append(label) }
            if spotting.contains(day) {
                parts.append(LoggedFlow.spotting.displayName)
            } else if hasEntry {
                parts.append(L10n.text("Other entry logged"))
            }
            return Day(
                id: day, number: String(day.day), isPeriod: isPeriod, isPredicted: isPredicted, isFertile: isFertile,
                hasEntry: hasEntry,
                isToday: day == record.today, isFuture: day > record.today,
                accessibilityLabel: parts.joined(separator: ", ")
            )
        }
        let ahead = [range?.upperBound, fertile?.days?.upperBound].compactMap { $0 }
        let last = MonthGrid.firstDay(of: ahead.reduce(record.today, max))
        state = .ready(
            Screen(
                title: MonthGrid.title(of: month, calendar: calendar, locale: locale),
                leadingBlanks: MonthGrid.mondayIndex(of: month, calendar: calendar),
                days: days,
                canShowNextMonth: month < last,
                prediction: range.map {
                    L10n.format("Next period: between {1} and {2}", dates($0.lowerBound), dates($0.upperBound))
                },
                predictionEvidence: predicted.map {
                    L10n.format("Evidence: {1}", $0.evidence.level.displayName)
                },
                fertile: fertile,
                notice: record.reading.isComplete
                    ? nil : L10n.text("Apple Health could not be read, so nothing is estimated from your periods.")
            )
        )
    }

    /// Answers given elsewhere show nothing in the log sheet, so they leave no mark.
    private nonisolated static func hasSheetAnswer(_ log: CycleDayLog) -> Bool {
        var shown = log
        shown.longCycle = nil
        shown.sessionOption = nil
        return shown != CycleDayLog(day: log.day)
    }

    private func fullDate(_ day: CalendarDay) -> String {
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        return day.startDate(in: calendar).formatted(style.weekday(.wide).day().month(.wide).year())
    }
}
