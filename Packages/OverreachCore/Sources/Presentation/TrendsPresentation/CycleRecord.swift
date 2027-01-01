import Analytics
import Domain
import Foundation

/// What the cycle screens read: the profile, the merged bleeding and the log, as far back as they go.
struct CycleRecord: Sendable {
    /// Years read: a gap without bleeding is seen only if the older records are passed too.
    static let years = 100

    let profile: AthleteProfile
    let reading: CycleReading
    let logs: [CycleDayLog]
    let today: CalendarDay

    /// - Parameter cycle: the merged source (`LoggedCycleSource`), so manual logging works without Apple Health.
    /// - Returns: `nil` with tracking off, before any cycle data is read.
    static func load(
        cycle: any CycleSource, logs: any CycleLogRepository, profiles: any ProfileRepository,
        today: CalendarDay, calendar: Calendar
    ) async throws -> CycleRecord? {
        let profile = try await profiles.profile()
        guard profile.cycleTracking != .off, profile.sex != .male else { return nil }
        let range = today.adding(days: -years * 366, calendar: calendar)...today
        let reading = try await cycle.cycleReading(in: range)
        return CycleRecord(
            profile: profile, reading: reading, logs: try await logs.cycleLogs(in: range), today: today
        )
    }

    /// Predictions, phases and regularity exist only here.
    var isNaturalCycle: Bool { profile.tracksNaturalCycle }

    func history(calendar: Calendar) -> CycleHistory {
        CycleHistory(
            events: reading.events, logs: logs, pausedUntil: profile.cyclePausedUntil,
            contraceptionStopDay: profile.contraceptionStopDay,
            isComplete: reading.isComplete, on: today, calendar: calendar
        )
    }

    func referral(calendar: Calendar) -> CycleReferral.Result {
        CycleReferral.evaluate(
            CycleReferral.Input(
                today: today, mode: profile.cycleTracking, events: reading.events, logs: logs,
                isComplete: reading.isComplete, birthYear: profile.birthYear,
                pregnancyOrBreastfeeding: profile.isPregnantOrBreastfeeding,
                noPeriodForAYear: profile.noPeriodForAYear,
                cycleRecordsCompleteFrom: profile.fuellingContext?.cycleRecordsCompleteFrom,
                previouslyIrregular: profile.fuellingContext?.previouslyIrregular ?? false,
                pausedUntil: profile.cyclePausedUntil,
            contraceptionStopDay: profile.contraceptionStopDay
            ),
            calendar: calendar
        )
    }
}

/// Dates as the cycle screens show them.
struct CycleDateText {
    let calendar: Calendar
    let locale: Locale

    func callAsFunction(_ day: CalendarDay) -> String {
        day.startDate(in: calendar).formatted(
            Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, timeZone: calendar.timeZone)
        )
    }

    func dayAndMonth(_ day: CalendarDay) -> String {
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        return day.startDate(in: calendar).formatted(style.day().month(.abbreviated))
    }
}
