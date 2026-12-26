import Domain
import Foundation

func expectedBlockInterval(year: Int, month: Int, from: Int, to last: Int, calendar: Calendar) -> String {
    let style = Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone).day().month(.abbreviated).year()
    func formatted(_ day: Int) -> String {
        CalendarDay(year: year, month: month, day: day).startDate(in: calendar).formatted(style)
    }
    return "\(formatted(from))–\(formatted(last))"
}
