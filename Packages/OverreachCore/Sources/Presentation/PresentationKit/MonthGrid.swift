import Domain
import Foundation

/// The arithmetic of a month grid with Monday first.
public enum MonthGrid {
    public static func firstDay(of day: CalendarDay) -> CalendarDay {
        CalendarDay(year: day.year, month: day.month, day: 1)
    }

    /// The same day `months` months later (or earlier), for first days of a month.
    public static func month(_ month: CalendarDay, adding months: Int, calendar: Calendar) -> CalendarDay {
        let start = month.startDate(in: calendar)
        return CalendarDay(calendar.date(byAdding: .month, value: months, to: start) ?? start, calendar: calendar)
    }

    /// Blanks before this day in its week: 0 for a Monday.
    public static func mondayIndex(of day: CalendarDay, calendar: Calendar) -> Int {
        let weekday = calendar.component(.weekday, from: day.startDate(in: calendar))  // 1 = Sunday
        return (weekday + 5) % 7
    }

    /// The column headers, Monday first.
    public static func weekdays(calendar: Calendar, locale: Locale) -> [(symbol: String, name: String)] {
        var localized = calendar
        localized.locale = locale
        let symbols = localized.veryShortStandaloneWeekdaySymbols
        let names = localized.standaloneWeekdaySymbols
        // Calendar lists Sunday first.
        return (0..<7).map { (symbols[($0 + 1) % 7], names[($0 + 1) % 7]) }
    }

    public static func days(of month: CalendarDay, calendar: Calendar) -> [CalendarDay] {
        let count = calendar.range(of: .day, in: .month, for: month.startDate(in: calendar))?.count ?? 30
        return (1...count).map { CalendarDay(year: month.year, month: month.month, day: $0) }
    }

    public static func title(of month: CalendarDay, calendar: Calendar, locale: Locale) -> String {
        let style = Date.FormatStyle(
            locale: locale, calendar: calendar, timeZone: calendar.timeZone, capitalizationContext: .standalone
        )
        return month.startDate(in: calendar).formatted(style.month(.wide).year())
    }
}
