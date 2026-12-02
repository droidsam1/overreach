import Domain
import Foundation

/// The last seven nights of sleep duration: coverage, short nights and the usual night (`readiness-sleep`).
/// Descriptive only. It never changes the readiness level, and it makes no claim about illness or injury.
public struct WeeklySleep: Hashable, Sendable {
    public struct Settings: Hashable, Sendable {
        public var days: Int
        /// Fewest nights with data before a usual (median) night is reported.
        public var minimumNights: Int
        /// A night under this is short. Same floor as the daily sleep rule.
        public var shortHours: Double
        /// Usual sleep under this gets the guidance tip.
        public var guidanceHours: Double
        /// Longer values are rejected as bad data, as in the daily sleep rule.
        public var maximumHours: Double

        public init(
            days: Int = 7, minimumNights: Int = 3, shortHours: Double = 6, guidanceHours: Double = 7,
            maximumHours: Double = ReadinessRules.Settings().maximumSleepHours
        ) {
            self.days = days
            self.minimumNights = minimumNights
            self.shortHours = shortHours
            self.guidanceHours = guidanceHours
            self.maximumHours = maximumHours
        }
    }

    public let days: Int
    /// Nights in the window with a valid duration. Nights without data are not counted as short.
    public let nightsWithData: Int
    public let shortNights: Int
    /// Median valid night in hours; `nil` below `Settings.minimumNights`.
    public let usualHours: Double?
    public let shortHours: Double
    public let guidanceHours: Double
    /// Usual sleep is under the guidance hours.
    public let usualIsBelowGuidance: Bool

    /// `nil` when no night in the window has valid data.
    public init?(
        history: [DailyMetrics], today: CalendarDay, settings: Settings = Settings(), calendar: Calendar = .current
    ) {
        let window = Set((0..<max(settings.days, 1)).map { today.adding(days: -$0, calendar: calendar) })
        var byDay: [CalendarDay: Double] = [:]
        for metrics in history where window.contains(metrics.day) {
            guard byDay[metrics.day] == nil, let seconds = metrics.sleepSeconds, seconds.isFinite, seconds > 0,
                  seconds / 3_600 <= settings.maximumHours else { continue }
            byDay[metrics.day] = seconds / 3_600
        }
        guard !byDay.isEmpty else { return nil }
        let hours = byDay.values.sorted()
        days = window.count
        nightsWithData = hours.count
        shortNights = hours.filter { $0 < settings.shortHours }.count
        let usual: Double? = hours.count >= settings.minimumNights
            ? (hours.count.isMultiple(of: 2)
                ? (hours[hours.count / 2 - 1] + hours[hours.count / 2]) / 2 : hours[hours.count / 2])
            : nil
        usualHours = usual
        shortHours = settings.shortHours
        guidanceHours = settings.guidanceHours
        usualIsBelowGuidance = usual.map { $0 < settings.guidanceHours } ?? false
    }
}
