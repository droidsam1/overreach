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

    /// When a Health read fails, the logged events are still returned. With none of them, the Health error is thrown:
    /// an unread source must not look like a confirmed absence of bleeding.
    public func menstrualEvents(in range: ClosedRange<CalendarDay>) async throws -> [MenstrualEvent] {
        let (reading, failure) = try await read(in: range)
        if let failure, reading.events.isEmpty { throw failure }
        return reading.events
    }

    /// Without Health on this install the log is the whole picture; after a failed read of either source it is
    /// incomplete. A failed log read keeps the Health events, which can still call for care.
    public func cycleReading(in range: ClosedRange<CalendarDay>) async throws -> CycleReading {
        try await read(in: range).reading
    }

    private func read(
        in range: ClosedRange<CalendarDay>
    ) async throws -> (reading: CycleReading, failure: (any Error)?) {
        var logged: [CycleDayLog] = []
        var events: [MenstrualEvent] = []
        var failure: (any Error)?
        var logFailure: (any Error)?
        do {
            logged = try await logs.cycleLogs(in: range)
        } catch let error as CancellationError {
            throw error
        } catch {
            logFailure = error
        }
        do {
            events = try await health?.menstrualEvents(in: range) ?? []
        } catch is CycleSourceUnavailable {
            // Nothing to miss: the log is used as it is.
        } catch let error as CancellationError {
            throw error
        } catch {
            failure = error
        }
        if let logFailure {
            if events.isEmpty { throw logFailure }
            failure = logFailure
        }
        let merged = CycleLogMerge.events(health: events, logs: logged)
        return (CycleReading(events: merged, isComplete: failure == nil), failure)
    }
}
