import AIExchange
import Domain
import Foundation

extension AskAIModel {
    /// Read whatever the choice; it leaves the device only when cycle data is included (`selectingMetrics`).
    /// A failed log read shares nothing about the cycle.
    static func cycleContext(
        profile: AthleteProfile?, cycle: (any CycleSource)?, logs: (any CycleLogRepository)?,
        period: ClosedRange<CalendarDay>, calendar: Calendar
    ) async -> ContextPack.Cycle? {
        guard let profile, profile.readsCycleData, let logs else { return nil }
        // As far back as the cycle screens read.
        let range = period.upperBound.adding(days: -100 * 366, calendar: calendar)...period.upperBound
        guard let stored = try? await logs.cycleLogs(in: range) else { return nil }
        let reading: CycleReading
        if let cycle {
            reading = (try? await cycle.cycleReading(in: range)) ?? CycleReading(events: [], isComplete: false)
        } else {
            reading = CycleReading(events: CycleLogMerge.events(health: [], logs: stored))
        }
        return ContextCycleBuilder.build(
            profile: profile, reading: reading, logs: stored, period: period, calendar: calendar
        )
    }
}
