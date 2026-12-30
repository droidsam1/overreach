/// Combines the bleeding read from Apple Health with the cycle log. What the person logged wins.
public enum CycleLogMerge {
    /// Events sorted by day. A logged `noFlow` or `spotting` removes the day, a logged flow replaces Health's event,
    /// and a log without a flow answer only marks the period start.
    public static func events(health: [MenstrualEvent], logs: [CycleDayLog]) -> [MenstrualEvent] {
        var byDay = Dictionary(grouping: health, by: \.day)
        for log in logs {
            if let flow = log.flow {
                byDay[log.day] = flow.menstrualFlow.map {
                    [MenstrualEvent(day: log.day, flow: $0, isCycleStart: log.isPeriodStart, source: .manual)]
                }
            } else if log.isPeriodStart {
                let existing = byDay[log.day]
                    ?? [MenstrualEvent(day: log.day, flow: .unspecified, source: .manual)]
                byDay[log.day] = existing.map { event in
                    var start = event
                    start.isCycleStart = true
                    return start
                }
            }
        }
        return byDay.keys.sorted().flatMap { byDay[$0] ?? [] }
    }
}

/// The cycle source every consumer reads: Apple Health (optional) merged with the log. Nothing is written to Health.
public struct LoggedCycleSource: CycleSource {
    private let health: (any CycleSource)?
    private let logs: any CycleLogRepository

    public init(health: (any CycleSource)?, logs: any CycleLogRepository) {
        self.health = health
        self.logs = logs
    }

    /// When Health fails, the logged events are still returned. With none of them, the Health error is thrown: an
    /// unread source must not look like a confirmed absence of bleeding to the referral rules.
    public func menstrualEvents(in range: ClosedRange<CalendarDay>) async throws -> [MenstrualEvent] {
        let logged = try await logs.cycleLogs(in: range)
        do {
            let read = try await health?.menstrualEvents(in: range) ?? []
            return CycleLogMerge.events(health: read, logs: logged)
        } catch {
            let manual = CycleLogMerge.events(health: [], logs: logged)
            guard !manual.isEmpty else { throw error }
            return manual
        }
    }
}
