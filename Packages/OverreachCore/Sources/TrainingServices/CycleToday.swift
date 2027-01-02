import Analytics
import Domain
import Foundation

/// The cycle inputs of one day, read once for Today and the plan (ADR-0035). Empty with tracking off.
public struct CycleToday: Hashable, Sendable {
    public var facts = CycleDayFacts()
    /// Today's log, if any.
    public var log: CycleDayLog?
    public var symptomDays: Set<CalendarDay> = []
    /// The log could not be read, so symptoms and referrals may be missing.
    public var logReadFailed = false

    public init() {}

    public var symptoms: CycleSymptoms? { log?.symptoms }
    public var option: CycleSessionOption? { log?.sessionOption }
}

extension TrainingRecordLoader {
    /// As far back as the cycle screens read.
    static let cycleYears = 100

    func readCycleToday(profile: AthleteProfile?, today: CalendarDay, calendar: Calendar) async -> CycleToday {
        var result = CycleToday()
        guard let profile, profile.readsCycleData, let cycleLogs else { return result }
        let range = today.adding(days: -Self.cycleYears * 366, calendar: calendar)...today
        let logs = try? await cycleLogs.cycleLogs(in: range)
        var reading: CycleReading?
        if let cycle {
            reading = try? await cycle.cycleReading(in: range)
        } else {
            reading = CycleReading(events: CycleLogMerge.events(health: [], logs: logs ?? []))
        }
        result.logReadFailed = logs == nil
        result.log = logs?.last { $0.day == today }
        result.symptomDays = CycleSymptomDays.days(in: logs ?? [])
        result.facts = CycleDayFacts.evaluate(
            CycleReferral.Input(
                today: today, mode: profile.cycleTracking, events: reading?.events ?? [], logs: logs ?? [],
                isComplete: logs != nil && reading?.isComplete == true, birthYear: profile.birthYear,
                pregnancyOrBreastfeeding: profile.isPregnantOrBreastfeeding,
                pausedUntil: profile.cyclePausedUntil,
            contraceptionStopDay: profile.contraceptionStopDay
            ),
            calendar: calendar
        )
        return result
    }
}
